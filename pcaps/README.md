# Zachycený provoz (pcap)

Ukázkové zachyty jednotlivých útočných scénářů. Slouží k dokumentaci
a hlavně k **offline testování pravidel** bez spuštěné laboratoře.

## Jak pcapy vznikají

Spuštěním útočného scénáře s `PCAP=1` (tcpdump běží v kontejneru `attacker`
a ukládá do této složky):

```bash
PCAP=1 RESET=1 ./attacks/run.sh all      # scan, enum, bruteforce, invite-flood, spit
PCAP=1 ./attacks/run.sh normal           # legitimní provoz (baseline)
```

Zachytává se `udp port 5060` (SIP) a `udp portrange 10000-20000` (RTP).

## Offline test pravidel nad pcapem

Pravidla jde ověřit proti zachycenému souboru i bez laboratoře – Suricata
přečte pcap v režimu `-r`:

```bash
# z kořene repozitáře, přes dočasný kontejner Suricaty 8.0.8
docker run --rm \
  -v "$PWD/suricata/suricata.yaml:/etc/suricata/suricata.yaml:ro" \
  -v "$PWD/suricata/rules:/etc/suricata/rules:ro" \
  -v "$PWD/pcaps:/pcaps:ro" \
  -v "$PWD/pcaps/out:/var/log/suricata" \
  jasonish/suricata:8.0.8 \
  suricata -c /etc/suricata/suricata.yaml -l /var/log/suricata -r /pcaps/bruteforce.pcap

# alerty pak najdeš v pcaps/out/fast.log a pcaps/out/eve.json
```

Na Windows (Git Bash) předřaď příkaz `MSYS_NO_PATHCONV=1`, jinak se cesty
uvnitř kontejneru (`/pcaps`, `/etc/...`) přepíšou na cesty na disku C:.
Bez přepínače `-l` se logy nezapíšou do připojené složky.

Offline běh je ideální při ladění pravidel: změníš `voip.rules`, pustíš nad
stejným pcapem a hned vidíš rozdíl – bez nutnosti znovu provádět útok.

## Pozn.

- Soubory `.pcap` se běžně **commitují** (jsou to malé ukázky). Pokud by byly
  velké, zvaž jejich vyloučení v `.gitignore`.
- Výstupní složka `pcaps/out/` je pracovní (logy z offline běhů) – commitovat
  ji netřeba.
