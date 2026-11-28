# Současný stav (state of the art)

## IDS a IPS

**IDS** (Intrusion Detection System) sleduje síťový provoz a při rozpoznání
podezřelého vzoru vygeneruje poplach (alert) – je pasivní, provoz neovlivňuje.
**IPS** (Intrusion Prevention System) je zapojen „inline" (v cestě paketů)
a umí útok nejen nahlásit, ale i **zahodit** (drop). Cenou za aktivní zásah je
riziko, že chybné pravidlo zablokuje legitimní provoz (false positive), proto se
IPS obvykle nasazuje až po odladění pravidel v režimu IDS.

Detekce bývá dvojího druhu:

- **Signaturní** – hledání známého vzoru (např. řetězec v hlavičce). Spolehlivé
  na známé nástroje, ale snadno obejitelné změnou vzoru.
- **Behaviorální / frekvenční** – vyhodnocení chování v čase (např. „příliš
  mnoho registrací z jednoho zdroje"). Zachytí i útok, který mění signaturu.

Dobrá sada kombinuje obojí – což dělají i pravidla v tomto projektu.

## Suricata vs. Snort vs. Zeek

| | **Suricata** | **Snort** | **Zeek** |
|---|---|---|---|
| Typ | IDS/IPS | IDS/IPS | síťový analyzátor (NSM) |
| Model | signaturní + aplikační parsery | signaturní | skriptovací, událostní |
| Vlákna | nativně vícevláknová | Snort 2 jednovláknový, Snort 3 vícevláknový | vícevláknové |
| Pravidla | vlastní, kompatibilní se Snort syntaxí | nativní | skripty v jazyce Zeek |
| SIP | aplikační parser + klíčová slova `sip.*` | omezené (přes `content`) | analyzátor SIP → logy |

Pro tento projekt byla zvolena **Suricata**: je vícevláknová, má přímý aplikační
parser SIP (klíčová slova `sip.method`, `sip.uri`, `sip.stat_code` …) a podporuje
inline IPS přes NFQUEUE. Snort by posloužil podobně (syntaxe pravidel je blízká),
Zeek je spíš nástroj pro forenzní analýzu a logování než pro inline blokování.

## Podpora SIP a RTP v Suricatě

- **SIP** má Suricata jako plnohodnotný aplikační protokol. V 7.0 jsou dostupná
  klíčová slova `sip.method`, `sip.uri`, `sip.stat_code`, `sip.request_line`,
  `sip.response_line`, `sip.protocol`. Verze **8.0** přidává mj.
  `sip.user_agent`, `sip.from`, `sip.to`, `sip.via` – což umožňuje psát čistší
  pravidla bez hledání v syrovém payloadu.
- **RTP** (samotná hlasová data) **nemá v Suricatě aplikační parser** – ověřeno
  i ve verzi 8.0 (`suricata --list-app-layer-protos` RTP neobsahuje). Případná
  detekce útoků na RTP by proto musela jít přes obyčejná `udp` pravidla nad
  rozsahem portů, ne přes klíčová slova `rtp.*`.

> Projekt používá Suricatu **8.0** – verze 7.0 je od poloviny roku 2026 po konci
> podpory (EOL). Verze 8 navíc nabízí výše zmíněná novější SIP klíčová slova.

## Existující sady pravidel pro VoIP

Pro Suricatu/Snort existuje volná sada **Emerging Threats Open (ET Open)**, která
obsahuje i pravidla pro VoIP – typicky detekci nástroje SIPVicious podle hlavičky
`User-Agent: friendly-scanner`, hromadných `OPTIONS`/`REGISTER` apod. Tato
pravidla jsou dobrým základem, ale bývají obecná. Projekt píše **vlastní sadu**
cílenou na konkrétní útoky a laboratoř a porovnává přístup signaturní vs.
frekvenční.

## Typické útoky na SIP telefonii

| Fáze | Nástroj | Popis |
|---|---|---|
| Skenování | `svmap` (SIPVicious), `nmap` | najít aktivní SIP zařízení |
| Enumerace linek | `svwar` | zjistit, které účty (linky) existují |
| Hádání hesel | `svcrack` | slovníkový/brute-force útok na heslo linky |
| Zneužití účtu | – | **toll fraud** – drahé (mezinárodní) hovory na cizí účet |
| DoS | `sipp`, `inviteflood` | zahlcení ústředny záplavou `INVITE`/`REGISTER` |
| SPIT | `sipp` | hromadné nevyžádané (robotické) hovory |

Nástroj **SIPVicious** je de facto standard pro průzkum SIP a ve výchozím stavu
se představuje hlavičkou `User-Agent: friendly-scanner` – což je nejčastější
signatura pro jeho detekci.
