# Řešení

## Konfigurace Suricaty

Konfigurace (`suricata/suricata.yaml`) mění oproti výchozímu stavu jen to
podstatné:

- **Proměnné sítě** – `HOME_NET` a `SIP_SERVERS` ukazují na Asterisk
  (`172.28.0.10`), porty `SIP_PORTS` = 5060/5061, `RTP_PORTS` = 10000–20000.
- **Aplikační protokoly** – zapnutý parser `sip`. Parser `rtp` je sice v konfigu
  uveden, ale Suricata pro RTP žádný aplikační parser nemá, takže se fakticky
  ignoruje (viz [Současný stav](stav-poznani.md#podpora-sip-a-rtp-v-suricate)).
- **Výstupy** – `fast.log` (čitelné poplachy) a `eve.json` (JSON: alert, sip,
  flow, anomaly, stats).

Pravidla jsou ve složce `suricata/rules/`, vlastní sada v souboru `voip.rules`.

## Vlastní pravidla

Pravidla pokrývají jednotlivé fáze útoku. SID jsou z rozsahu 9000001–9000999.
Kombinují **signaturní** přístup (hledání známého nástroje) a **frekvenční**
přístup (vyhodnocení počtu událostí v čase přes `threshold`/`detection_filter`).

| SID | Útok | Princip |
|---|---|---|
| 9000001/2 | skenování SIPVicious | signatura – `User-Agent: friendly-scanner` / `sipvicious` |
| 9000010 | sken `OPTIONS` | frekvence `OPTIONS` z jednoho zdroje |
| 9000011 | enumerace / brute-force | frekvence `REGISTER` z jednoho zdroje |
| 9000020 | hádání hesla | mnoho odpovědí `401` na `REGISTER` k jednomu klientovi |
| 9000021 | odmítnutá autentizace | mnoho odpovědí `403` k jednomu klientovi |
| 9000030 | DoS | záplava `INVITE` (vysoká frekvence) |
| 9000040 | SPIT | trvalejší tok `INVITE` (nižší frekvence, delší okno) |

### Signatura – detekce skeneru

Od Suricaty 8 se hledá přímo v hlavičce `User-Agent` přes sticky buffer
`sip.user_agent` (čistší než hledání v syrovém payloadu). `threshold:type limit`
omezí poplach na jeden za minutu a zdroj, aby sken nezahltil log:

```
alert sip any any -> $SIP_SERVERS any (msg:"VOIP SCAN SIPVicious friendly-scanner User-Agent";
    sip.user_agent; content:"friendly-scanner"; nocase;
    threshold:type limit, track by_src, count 1, seconds 60;
    classtype:attempted-recon; sid:9000001; rev:4;)
```

### Frekvenční pravidlo – hádání hesla

Útok `svcrack` posílá mnoho `REGISTER` a dostává mnoho `401`. Pravidlo počítá
odpovědi `401` směřující k jednomu klientovi. Aby ho nespouštěl i `INVITE` flood
(na který Asterisk také odpovídá `401`), je zúžené na `401` reagující na
`REGISTER` (kontrola `CSeq: … REGISTER`):

```
alert sip $SIP_SERVERS any -> any any (msg:"VOIP BRUTEFORCE many 401 to REGISTER (password guessing)";
    sip.stat_code; content:"401"; pkt_data; content:"CSeq|3a|"; nocase; content:"REGISTER"; nocase; distance:0;
    threshold:type both, track by_dst, count 20, seconds 30;
    classtype:attempted-user; sid:9000020; rev:2;)
```

`threshold:type both` zajistí **jeden poplach za okno** (ne na každý paket) –
bez něj generoval jeden útok stovky alertů.

## Útočné scénáře

Každý scénář se spouští jedním příkazem přes `attacks/run.sh`, který útok pustí
v kontejneru `attacker` a hned vypíše, které alerty Suricata vyhodila:

```bash
./attacks/run.sh scan         # svmap + nmap
./attacks/run.sh enum         # svwar
./attacks/run.sh bruteforce   # svcrack
./attacks/run.sh invite-flood # sipp – záplava INVITE
./attacks/run.sh spit         # sipp – INVITE na mnoho linek
./attacks/run.sh normal       # legitimní registrace + hovor (test falešných poplachů)
```

Užitečné přepínače: `RESET=1` restartuje před scénářem Suricatu (čisté okno pro
reprodukovatelné měření), `PCAP=1` uloží provoz do `pcaps/<scénář>.pcap`.
Scénáře pro `sipp` (registrace, SPIT) jsou v `attacks/sipp/`.

Zachycené `.pcap` jde přehrát přes Suricatu i offline (`suricata -r`), což je
ideální pro ladění pravidel bez spuštěné laboratoře – postup je v
`pcaps/README.md`.

## IPS režim (inline blokování)

V IPS režimu je Suricata zapojena inline přes **NFQUEUE**: pravidla `iptables`
přesměrují SIP provoz do fronty 0, odkud ho Suricata čte a vrací verdikt
accept/drop.

Protože image Suricaty nemá `iptables`, přidávají se pravidla NFQUEUE
z kontejneru `asterisk` (sdílí s Suricatou síťový namespace). Vše obstará skript
`lab/ips.sh`:

```bash
./lab/ips.sh on       # iptables NFQUEUE + Suricata do -q 0 (DROP sada)
./lab/ips.sh off      # zpět na IDS
./lab/ips.sh status   # aktuální režim
```

V IPS se načítá **oddělená sada s akcí `drop`** (`suricata/rules/voip-ips.rules`,
přes `suricata -S …`), takže IDS sada zůstává nedotčená. Rozdíly:

- Pravidla ve směru **od útočníka** mají akci `drop` (zahodí paket inline).
- Odpovědi ústředny (`401`/`403`) zůstávají `alert` – zahazovat odpovědi serveru
  útok nezastaví, jen rozbije provoz.
- Frekvenční pravidla používají `detection_filter` (zahodí **každý** paket po
  překročení prahu), ne `threshold:type both` (ten by zahodil jen první v okně).

Klíč k bezpečnému nasazení: `--queue-bypass` v `iptables` a `fail-open: yes`
v Suricatě – když na frontě nikdo neposlouchá (Suricata neběží), pakety normálně
projdou a laboratoř se neodřízne.
