# Stav projektu – pro Jardu

_Poslední aktualizace: 27. 11. 2026_

Ahoj Jardo, tady je přehled, kde projekt je, co chybí a co je potřeba udělat na tvé straně.

**Téma:** Advanced configuration of the Suricata IDS/IPS from the VoIP point of view (projekt č. 8).
E-mail s výběrem tématu je už odeslaný.

---

## ✅ Co je hotové

- **Repozitář** se strukturou projektu (viz [README](README.md)).
- **Docker laboratoř** (`lab/docker-compose.yml`) – tři kontejnery v síti `172.28.0.0/24`:

  | Kontejner | IP | Popis |
  |---|---|---|
  | `asterisk` | 172.28.0.10 | Asterisk 18.10, linky **1001** (heslo `1234` – schválně slabé) a **1002** |
  | `suricata` | sdílí síť s Asteriskem | Suricata 7.0.10, režim IDS, vidí veškerý provoz k ústředně |
  | `attacker` | 172.28.0.66 | SIPVicious, SIPp, nmap, hping3, tcpdump |

- **Konfigurace Suricaty** (`suricata/suricata.yaml`) – zapnuté SIP a RTP parsery, logy do `eve.json` a `fast.log`.
- **8 vlastních pravidel** (`suricata/rules/voip.rules`, SID 9000001–9000040):
  skenování, enumerace linek, brute-force hesel, INVITE flood, SPIT.
- **Ověřeno v laboratoři:** sken `svmap` → Suricata vyhodí alert `9000001`.
- **Kostra dokumentace** (`docs/`, MkDocs) a workflow pro publikaci na GitHub Pages.

## ❌ Co chybí

| # | Úkol | Poznámka |
|---|---|---|
| 1 | Otestovat zbývající útoky a doladit prahy pravidel | `svwar`, `svcrack`, INVITE flood (SIPp), SPIT – zatím netestováno |
| 2 | Skripty pro útočné scénáře do `attacks/` | aby šel každý test pustit jedním příkazem |
| 3 | Režim **IPS** (blokování přes NFQUEUE) | v compose je připravený, ale nevyzkoušený |
| 4 | Měření falešných poplachů | běžná registrace a hovor nesmí spouštět alerty |
| 5 | Případně další pravidla | anomálie v SIP hlavičkách, RTP, porovnání s ET Open pravidly |
| 6 | Zachycené `.pcap` ukázky do `pcaps/` | pro dokumentaci a offline testování |
| 7 | Dokumentace – všechny kapitoly v `docs/` | state of the art, laboratoř, řešení, výsledky, zdroje, **podíl autorů** |
| 8 | Zapnout GitHub Pages | až bude obsah v dokumentaci |
| 9 | Prezentace (10 min) | termín ověřit – 13. nebo 14. týden |

Rozdělení práce si domluvíme – vyplníme ho pak v tabulce v [README](README.md).

## 👉 Co musíš udělat ty

### 1. Přijmout pozvánku do repozitáře
Pozvánka ti přišla na e-mail přiřazený k GitHub účtu `jaroslavpetera`.
Případně ji najdeš na <https://github.com/michalkrizak/mkzo-suricata-voip/invitations>.

### 2. Nainstalovat Docker
- **Windows:** Docker Desktop (`winget install Docker.DockerDesktop`), pak restart, spustit Docker Desktop
  a počkat na **Engine running**. Potřebuje WSL2.
- **Linux:** Docker Engine + plugin `docker compose`.

### 3. Naklonovat a spustit laboratoř
```bash
git clone https://github.com/michalkrizak/mkzo-suricata-voip.git
cd mkzo-suricata-voip/lab
docker compose up -d --build
```
První build trvá pár minut (stahují se image).

### 4. Ověřit, že ti to funguje
```bash
docker compose ps                                       # všechny 3 kontejnery "running"
docker compose logs suricata | grep "rules successfully" # má být 8 rules successfully loaded, 0 failed
docker compose exec attacker sipvicious_svmap 172.28.0.10
cat logs/fast.log                                       # má tam být alert 9000001
```

Další užitečné příkazy:
```bash
docker compose exec attacker bash                          # shell útočníka
docker compose exec asterisk asterisk -rvvv                # konzole Asterisku
docker compose restart suricata                            # po změně pravidel/konfigurace
SURICATA_MODE=IPS docker compose up -d --force-recreate suricata   # přepnutí do IPS (netestováno)
```

## 🔀 Jak spolu pracujeme v gitu

- Každý úkol ve **vlastní větvi** (`git switch -c pravidla-bruteforce`), pak **pull request** do `main`.
- Commit zprávy česky, stručně co se změnilo.
- Před prací vždy `git pull`.
- Do `main` nepushovat přímo velké změny, ať si nepřepisujeme práci.

## ⚠️ Na co si dát pozor

- Používáme **Suricatu 7.0** – klíčová slova jako `sip.user_agent`, `sip.from` apod. jsou až v Suricatě 8.
  V 7.0 fungují `sip.method`, `sip.uri`, `sip.stat_code`, `sip.request_line`, `sip.response_line`,
  na zbytek je potřeba hledat přímo v payloadu (`content:"User-Agent|3a| ..."`).
- Soubory mají **LF** konce řádků (řeší `.gitattributes`) – skripty běží v Linuxových kontejnerech.
- Složka `lab/logs/` je v `.gitignore`, logy se necommitují.
