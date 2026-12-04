# Pokročilá konfigurace Suricata IDS/IPS z pohledu VoIP

Semestrální projekt č. 8 do předmětu **Multimediální komunikace a zabezpečení obsahu (MKZO)**,
VŠB-TUO, ZS 2026/2027.

**Autoři:** Michal Křižák, Jaroslav Petera

## Cíl projektu

Nasadit Suricatu jako IDS i IPS v prostředí VoIP (Asterisk, SIP/RTP), napsat vlastní detekční
pravidla pro typické útoky na SIP telefonii a ověřit je na reálném provozu z útočných nástrojů
(SIPVicious, SIPp, Nmap).

## Struktura repozitáře

| Složka | Obsah |
|---|---|
| `lab/` | Docker laboratoř: Asterisk (oběť), Suricata (IDS/IPS), útočník |
| `suricata/` | Konfigurace `suricata.yaml` a vlastní pravidla `rules/voip.rules` |
| `attacks/` | Skripty pro spuštění jednotlivých útočných scénářů |
| `pcaps/` | Zachycený provoz pro ukázky a offline testování pravidel |
| `docs/` | Dokumentace projektu (MkDocs, publikuje se jako web) |
| `presentation/` | Podklady k desetiminutové prezentaci |

## Rychlý start

Požadavky: Docker (Docker Desktop s WSL2 na Windows, nebo Docker Engine na Linuxu).

```bash
cd lab
docker compose up -d --build        # spustí Asterisk + Suricatu + útočníka
docker compose exec attacker bash   # shell v útočném kontejneru
docker compose logs -f suricata     # průběžné logy Suricaty
```

Alerty se ukládají do `lab/logs/eve.json` a `lab/logs/fast.log`.

### Útočné scénáře

Jedním příkazem z kořene repozitáře (viz [`attacks/README.md`](attacks/README.md)):

```bash
./attacks/run.sh scan|enum|bruteforce|invite-flood|spit|normal|all
```

### IDS vs. IPS režim

Výchozí je **IDS** (pasivní detekce). Přepnutí do **IPS** (inline blokování přes
NFQUEUE) obstará skript [`lab/ips.sh`](lab/ips.sh):

```bash
./lab/ips.sh on       # inline blokování: Suricata -q 0 + iptables NFQUEUE
./lab/ips.sh off      # zpět na IDS
./lab/ips.sh status   # aktuální režim
```

V IPS režimu se načítá sada s akcí `drop` (`suricata/rules/voip-ips.rules`).
Ověřeno: sken `svmap` je zahozen inline (ústředna neodpoví), legitimní
registrace a hovor projdou bez omezení.

## Rozdělení práce

| Část | Kdo |
|---|---|
| Laboratoř (Docker) | Michal Křižák |
| Pravidla Suricaty | Michal Křižák (první návrh), Jaroslav Petera (Suricata 8, doladění) |
| Útočné scénáře a testování | Jaroslav Petera |
| IPS režim | Jaroslav Petera |
| Dokumentace | Jaroslav Petera (texty), Michal Křižák (web) |
| Prezentace | Michal Křižák |

Podrobně viz kapitola [Podíl autorů](docs/index.md#podil-autoru) v dokumentaci.

## Požadavky zadání

1. Prezentace (10 min) a dokumentace formou webu: popis, řešení, závěr, podíl autorů, kódy.
2. Skupina max. 2 studenti.
3. Projekt obsahuje: název, popis tématu a state of the art, řešení, závěr a výsledky, zdroje.
4. Hodnocení: max. 15 bodů.
