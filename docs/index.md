# Pokročilá konfigurace Suricata IDS/IPS z pohledu VoIP

Semestrální projekt č. 8 – MKZO, VŠB-TUO, ZS 2026/2027.

**Autoři:** Michal Křižák, Jaroslav Petera

## O čem projekt je

Internetem dostupné VoIP ústředny (typicky Asterisk s protokolem SIP) jsou
trvalým cílem automatizovaných útoků – od skenování a enumerace linek přes
hádání hesel až po zneužití účtu k podvodnému volání (toll fraud), zahlcení
(DoS) nebo rozesílání nevyžádaných hovorů (SPIT).

Cílem projektu je nasadit **Suricatu** jako IDS i IPS do prostředí VoIP, napsat
vlastní detekční pravidla pro tyto útoky a **ověřit je na reálném provozu**
z útočných nástrojů (SIPVicious, SIPp, nmap) v izolované Docker laboratoři.

## Proč Suricata a proč na úrovni SIP

Obyčejný firewall vidí jen „UDP na port 5060". Suricata má aplikační parser
protokolu SIP, takže rozumí metodám (`REGISTER`, `INVITE`, `OPTIONS`),
stavovým kódům (`401`, `403`) i hlavičkám (`User-Agent`). Díky tomu umí odlišit
běžnou registraci telefonu od stovek pokusů o uhodnutí hesla a může provoz
nejen **detekovat** (IDS), ale v inline režimu i **blokovat** (IPS).

## Struktura dokumentace

| Kapitola | Obsah |
|---|---|
| [Současný stav](stav-poznani.md) | IDS/IPS obecně, Suricata vs. Snort vs. Zeek, podpora SIP/RTP, útoky na VoIP |
| [Laboratoř](laborator.md) | topologie, Docker, jak Suricata vidí provoz, IDS vs. IPS |
| [Řešení](reseni.md) | konfigurace Suricaty, vlastní pravidla, útočné scénáře, IPS |
| [Výsledky a závěr](zaver.md) | tabulka útok → detekce, falešné poplachy, blokování, omezení |
| [Zdroje](zdroje.md) | použité nástroje a literatura |

## Podíl autorů

| Oblast | Autor |
|---|---|
| Laboratoř (Docker, Asterisk, topologie) | Michal Křižák |
| Konfigurace Suricaty, první návrh pravidel | Michal Křižák |
| Přechod na Suricatu 8, doladění prahů pravidel | Jaroslav Petera |
| Útočné scénáře (`run.sh`, SIPp scénáře) a jejich testování | Jaroslav Petera |
| IPS režim (NFQUEUE, DROP sada, `ips.sh`) | Jaroslav Petera |
| Zachycené pcapy a offline testování | Jaroslav Petera |
| Texty dokumentace | Jaroslav Petera |
| Repozitář, web dokumentace (MkDocs, GitHub Pages) | Michal Křižák |
| Prezentace | Michal Křižák |

Zdrojové kódy (konfigurace, pravidla, skripty) jsou součástí
[repozitáře projektu](https://github.com/michalkrizak/mkzo-suricata-voip).
