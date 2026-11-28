# Výsledky a závěr

Všechny scénáře byly ověřeny na živé laboratoři (Suricata 8.0.8, IDS i IPS).
Měřeno v čistém okně (`RESET=1`), aby se detekční okna neprolínala mezi scénáři.

## Detekce (IDS)

| Scénář | Nástroj | Spuštěná pravidla (SID) | Poznámka |
|---|---|---|---|
| Skenování | `svmap` | **9000001** | svmap se hlásí jako `friendly-scanner` |
| Skenování | `nmap -sU` | – | čistý UDP sken bez SIP payloadu žádné pravidlo nechytí |
| Enumerace | `svwar` | **9000001** | Asterisk vrací 401 i pro neznámou linku → svwar enumeraci nedokončí |
| Hádání hesla | `svcrack` | **9000001, 9000011, 9000020** | nejsilnější scénář – tři pravidla najednou |
| DoS | `sipp` (INVITE flood) | **9000030** (+ 9000040) | vysoká frekvence INVITE |
| SPIT | `sipp` (mnoho linek) | **9000040** | nižší frekvence → nespustí flood 9000030 |
| Normální provoz | `sipp` (registrace + hovor) | **žádné** | žádný falešný poplach |

Po doladění prahů vydá každé frekvenční pravidlo **jeden poplach za okno** –
před doladěním generoval jeden útok stovky alertů (pravidla s `detection_filter`
hlásila každý paket po překročení prahu; přechod na `threshold:type both` to
vyřešil).

## Falešné poplachy

Scénář `normal` (korektní registrace linky 1001 a hovor na echo test) **nespustí
žádné pravidlo** – legitimní provoz je čistý. Důležité zjištění k metodice:
detekční okna se prolínají, takže `normal` spuštěný těsně po záplavě INVITE
může zdědit „nafouknuté" počítadlo. Nejde o falešný poplach normálního provozu,
ale o souběh oken – proto se pro čisté měření používá `RESET=1`.

## Blokování (IPS)

| Test | Výsledek |
|---|---|
| `svmap` sken v IPS | **zablokován inline** – `[Drop] 9000001`, ústředna neodpoví, svmap „found nothing" |
| Normální registrace + hovor | **projde** – 3/3 úspěšné hovory, žádný drop |
| Vypnutí IPS (`ips.sh off`) | IDS obnoveno, svmap zase dostane odpověď |

Blokování skeneru je deterministické a čisté. Potvrzuje se tím hlavní přínos
inline IPS: útok je zastaven dřív, než se dostane k ústředně.

## Omezení a poznatky

- **Vysokorychlostní flood se zahodí jen částečně.** Při přetížení pustí
  `fail-open` / `--queue-bypass` pakety skrz bez inspekce. Je to vědomý kompromis
  mezi bezpečností a dostupností – IPS raději propustí, než aby zahltil a shodil
  provoz.
- **Pravidlo SPIT (9000040) nerozliší SPIT od floodu** – počítá jen množství
  `INVITE` podle zdroje, ne počet *různých* volaných linek. Spustí se tedy i při
  záplavě na jednu linku. Rozlišení různých cílů by vyžadovalo Lua skript.
- **RTP nelze detekovat klíčovými slovy** – Suricata pro RTP nemá parser;
  případná pravidla by musela být obyčejná `udp`.
- **Obrana v samotném Asterisku je důležitá** – ústředna vrací `401` i na
  neznámé linky, čímž znemožní enumeraci (`svwar` neuspěje). IDS/IPS je doplněk,
  ne náhrada správně nastavené ústředny a silných hesel.

## Závěr

Suricata se osvědčila jako IDS i IPS pro prostředí VoIP. Vlastní sada pravidel
spolehlivě detekuje typické fáze útoku na SIP (skenování, enumeraci, hádání
hesla, DoS i SPIT), přičemž kombinace signaturního a frekvenčního přístupu
pokrývá i nástroje, které by měnily svou signaturu. V inline režimu dokáže útok
i aktivně zablokovat, aniž by omezila legitimní hovory.

Klíčové bylo **doladění prahů** (jeden poplach za okno místo stovek) a
**zúžení pravidel** tak, aby se vzájemně nepřekrývala (např. oddělení hádání
hesla od `INVITE` floodu). Projekt zároveň ukázal praktická omezení – absenci
parseru RTP, obtížnou detekci SPIT a chování `fail-open` při zahlcení – která
je v reálném nasazení potřeba vzít v úvahu.
