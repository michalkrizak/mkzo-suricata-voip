# Útočné scénáře

Skripty se spouští z útočného kontejneru (`docker compose exec attacker bash`).
Cíl útoků: Asterisk na `172.28.0.10:5060`.

| Scénář | Nástroj | Očekávaná pravidla (SID) |
|---|---|---|
| Skenování SIP zařízení | `svmap`, `nmap -sU -p 5060` | 9000001, 9000002, 9000010 |
| Enumerace linek | `svwar` | 9000011 |
| Brute-force hesla | `svcrack` | 9000020, 9000021 |
| INVITE flood | `sipp` | 9000030 |
| SPIT | `sipp` se seznamem cílů | 9000040 |

Skripty pro jednotlivé scénáře budou doplněny.
