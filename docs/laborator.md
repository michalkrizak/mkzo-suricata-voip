# Laboratoř

Celá laboratoř je postavená v Dockeru (`lab/docker-compose.yml`), takže ji lze
spustit jedním příkazem a je izolovaná – útočí se jen na vlastní kontejner.

## Topologie

Tři kontejnery v privátní síti `172.28.0.0/24`:

| Kontejner | IP | Role | Nástroje |
|---|---|---|---|
| `asterisk` | 172.28.0.10 | **oběť** – ústředna | Asterisk 18.10, linky 1001 a 1002 |
| `suricata` | sdílí síť s Asteriskem | **senzor** – IDS/IPS | Suricata 8.0.8 |
| `attacker` | 172.28.0.66 | **útočník** | SIPVicious, SIPp, nmap, hping3, tcpdump |

Linka **1001** má schválně slabé heslo `1234` – je to cíl útoku na hesla.
Linka **1002** má silné heslo (kontrola, že útok neuspěje všude).

```
            SIP / RTP
 attacker  ─────────────▶  asterisk  ◀── odposlech/inline ──  suricata
 .66                        .10                                (sdílí namespace .10)
```

## Jak Suricata vidí provoz

Suricata je ve Compose nastavená na `network_mode: "service:asterisk"`, tj.
**sdílí síťový namespace s Asteriskem**. Vidí proto veškerý provoz přicházející
k ústředně, aniž by bylo potřeba zrcadlit porty nebo přidávat další směrovač.

> ⚠️ **Důsledek:** po restartu kontejneru `asterisk` se namespace vytvoří znovu
> a Suricata „oslepne" (`af-packet: eth0: Network is down`). Po restartu
> Asterisku (nebo změně jeho konfigurace) je proto nutné restartovat i Suricatu:
> `docker compose restart suricata`.

## Režim IDS vs. IPS

Režim přepíná proměnná `SURICATA_MODE` (výchozí `IDS`):

- **IDS** – pasivní odposlech rozhraní: `suricata -i eth0`. Provoz jen sleduje
  a loguje poplachy.
- **IPS** – inline přes **NFQUEUE**: `suricata -q 0`. Pakety jsou do Suricaty
  přesměrovány pravidly `iptables` a Suricata vrací verdikt accept/drop.

Protože image Suricaty neobsahuje `iptables`, přidávají se pravidla NFQUEUE
z kontejneru `asterisk` (sdílí namespace). Celé přepnutí obstará skript
`lab/ips.sh` (`on` / `off` / `status`) – podrobnosti v kapitole
[Řešení](reseni.md#ips-rezim-inline-blokovani).

## Spuštění

```bash
cd lab
docker compose up -d --build        # Asterisk + Suricata + útočník
docker compose ps                   # všechny tři „running"
docker compose logs -f suricata     # průběžné logy
```

Poplachy se zapisují do `lab/logs/fast.log` (přehledně) a `lab/logs/eve.json`
(strojově zpracovatelné JSON).
