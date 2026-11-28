# Útočné scénáře

Každý scénář se spouští **jedním příkazem z hostitele** (ne zevnitř kontejneru)
pomocí `run.sh`. Skript sám spustí útok v kontejneru `attacker`, chvíli počká
a vypíše, které alerty Suricata vyhodila (z `lab/logs/fast.log`) + shrnutí podle SID.

```bash
# z kořene repozitáře, laboratoř musí běžet (cd lab && docker compose up -d)
./attacks/run.sh scan          # svmap + nmap -sU
./attacks/run.sh enum          # svwar --force (enumerace linek)
./attacks/run.sh bruteforce    # svcrack (hádání hesla linky 1001)
./attacks/run.sh invite-flood  # sipp – záplava INVITE
./attacks/run.sh spit          # sipp – INVITE na mnoho různých linek
./attacks/run.sh normal        # legitimní registrace + hovor (test falešných poplachů)
./attacks/run.sh all           # scan, enum, bruteforce, invite-flood, spit za sebou
```

Argumenty navíc se předají nástroji, např. `./attacks/run.sh enum -e1000-1050`.
Čekací dobu na dopsání alertů lze změnit přes `SETTLE=5 ./attacks/run.sh ...`.

**Pro reprodukovatelné měření** (výsledková tabulka) spouštěj s `RESET=1`, které
před každým scénářem restartuje Suricatu a vyčistí stav počítadel
`detection_filter`:

```bash
RESET=1 ./attacks/run.sh bruteforce
```

Jinak se detekční okna prolínají mezi scénáři – např. INVITE flood nafoukne
počítadlo INVITE/401, které pak spustí alert i u následně puštěného `normal`.
(To není falešný poplach normálního provozu, ale důsledek souběhu oken.)

**Zachytávání pcap:** s `PCAP=1` uloží každý scénář provoz do
`pcaps/<scénář>.pcap` (přes tcpdump v kontejneru `attacker`). Tyto soubory jdou
testovat offline bez laboratoře – viz [`pcaps/README.md`](../pcaps/README.md).

```bash
PCAP=1 RESET=1 ./attacks/run.sh all
```

Cíl útoků: Asterisk na `172.28.0.10:5060`. Linka **1001** má schválně slabé
heslo `1234`.

## Ověřené výsledky (Suricata 8.0.8, IDS režim)

Měřeno s `RESET=1` (čisté okno). Počty alertů jsou po doladění prahů – každé
frekvenční pravidlo vydá **jeden alert za okno** (dřív to byly stovky).

| Scénář | Nástroj | Pozorované alerty (SID) | Poznámka |
|---|---|---|---|
| `scan` | `svmap` | **9000001** (1×) | svmap se hlásí jako `friendly-scanner` |
| `scan` | `nmap -sU -p5060` | – | čistý UDP sken bez SIP payloadu žádné pravidlo nechytí |
| `enum` | `svwar --force` | **9000001** (1×) | Asterisk vrací 401 i pro neznámou linku → svwar enumeraci **nedokončí** |
| `bruteforce` | `svcrack` | **9000001, 9000011, 9000020** (po 1×) | nejsilnější scénář – tři pravidla najednou |
| `invite-flood` | `sipp` (100/s) | **9000030** (+ 9000040) | vysoká frekvence INVITE; 9000020 už se díky zúžení nespouští |
| `spit` | `sipp` (5/s, 30 linek) | **9000040** | nízká frekvence na mnoho cílů → nespustí flood 9000030 |
| `normal` | `sipp` (registrace + hovor) | – | **žádný alert** = žádný falešný poplach ✅ |

Soubory sipp scénářů a vstupů jsou v `sipp/` (`normal.xml`, `spit.xml`,
`spit-targets.csv`).

## Doladění pravidel – co bylo vyřešeno a co zůstává

Vyřešeno (viz `suricata/rules/voip.rules`):

1. **Záplava alertů odstraněna.** Frekvenční pravidla přešla z `detection_filter`
   na `threshold:type both` (1 alert/okno); signatury 9000001/9000002 mají
   `threshold:type limit` (1 alert/min/zdroj). Z ~200 alertů na scénář je 1.
2. **9000020 zúženo na brute-force REGISTERu.** Přidán match na `CSeq: ... REGISTER`,
   takže INVITE flood (na který Asterisk také posílá 401) už 9000020 nespouští.

Zůstává k rozhodnutí / do dokumentace:

3. **9000040 (SPIT) stále nerozliší SPIT od floodu.** Počítá jen množství INVITE
   podle zdroje, ne počet *různých* cílů → spustí se i při záplavě na jednu linku.
   Rozlišení různých cílů by vyžadovalo Lua skript. Zatím odlišeno jen prahem
   (nižší frekvence, delší okno než 9000030).
4. **9000010 (OPTIONS flood) se v laboratoři prakticky nespustí.** Suricata vidí
   jen provoz k ústředně; svmap pošle Asterisku jediný OPTIONS.
5. **svwar/svcrack/svmap se defaultně hlásí jako `friendly-scanner`** → signaturu
   9000001 spustí dřív než frekvenční pravidla. Pro čistou demonstraci jen
   frekvenčních pravidel by bylo potřeba User-Agent podvrhnout.
6. **IPS režim.** `threshold:type both` vydá jen první paket okna; pro reálné
   blokování (drop každého paketu po překročení prahu) bývá v IPS vhodnější
   `detection_filter`. Vyřešit při implementaci IPS (úkol č. 3).

## ⚠️ Důležité – sdílený síťový namespace

Suricata běží v `network_mode: service:asterisk`, takže **po každém restartu
kontejneru `asterisk` oslepne** (`af-packet: eth0: Network is down`). Po restartu
Asterisku (nebo po změně jeho konfigurace) vždy:

```bash
cd lab && docker compose restart suricata
```

Totéž platí po změně pravidel/konfigurace Suricaty.
