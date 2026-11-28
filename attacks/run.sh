#!/usr/bin/env bash
# Spouštěč útočných scénářů pro laboratoř MKZO Suricata/VoIP.
#
# Běží na HOSTU (ne uvnitř kontejneru) – orchestruje útok v kontejneru
# `attacker` a hned ukáže, které alerty Suricata vyhodila.
#
# Použití:
#   ./attacks/run.sh <scénář> [argumenty navíc pro nástroj]
#
# Scénáře:
#   scan          svmap + nmap -sU  – skenování SIP zařízení         (čeká 9000001/2, 9000010)
#   enum          svwar             – enumerace linek (REGISTER)     (čeká 9000011)
#   bruteforce    svcrack           – hádání hesla linky 1001        (čeká 9000020/21, příp. 9000011)
#   invite-flood  sipp              – záplava INVITE                 (čeká 9000030)
#   spit          sipp              – hovory na mnoho různých linek  (čeká 9000040)
#   normal        sipp              – legitimní registrace + hovor   (NEMĚL by nic spustit – test falešných poplachů)
#   all           spustí scan, enum, bruteforce, invite-flood, spit za sebou
#
# Proměnné prostředí:
#   RESET=1    před každým scénářem restartuje Suricatu (čisté okno pro měření)
#   PCAP=1     zachytí provoz scénáře do pcaps/<scénář>.pcap (tcpdump v attackeru)
#   SETTLE=N   čekání na dopsání alertů (výchozí 3 s)
#
# Příklady:
#   ./attacks/run.sh scan
#   RESET=1 ./attacks/run.sh bruteforce
#   PCAP=1 RESET=1 ./attacks/run.sh all          # čisté měření + zachyť pcapy
#   ./attacks/run.sh enum -e1000-1050            # vlastní rozsah linek pro svwar

set -u

# --- Umístění a společné proměnné ------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
LAB_DIR="$REPO_DIR/lab"
FASTLOG="$LAB_DIR/logs/fast.log"

TARGET_IP="172.28.0.10"
TARGET_PORT="5060"
COMPOSE="docker compose -f $LAB_DIR/docker-compose.yml"

# Jak dlouho počkat, než Suricata dopíše alerty do fast.log (sekundy).
SETTLE="${SETTLE:-3}"

# barvy jen když píšeme do terminálu
if [ -t 1 ]; then B=$'\033[1m'; G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; N=$'\033[0m'
else B=; G=; Y=; R=; N=; fi

say()  { printf '%s\n' "${B}==>${N} $*"; }
warn() { printf '%s\n' "${Y}!! ${N} $*" >&2; }
die()  { printf '%s\n' "${R}CHYBA:${N} $*" >&2; exit 1; }

in_attacker() { $COMPOSE exec -T attacker "$@"; }

# --- Zachytávání pcap (PCAP=1) ---------------------------------------------
# Spustí tcpdump v kontejneru attacker a uloží provoz do pcaps/<scénář>.pcap.
# Soubor jde pak testovat offline: suricata -r pcaps/<scénář>.pcap -S ... -l ...
# Pozn.: cesty v kontejneru začínají "//" kvůli Git Bash (MSYS) na Windows.
CAP_FILTER="udp port 5060 or (udp portrange 10000-20000)"

start_capture() {
  local name="$1"
  [ "${PCAP:-0}" = "1" ] || return 0
  say "PCAP=1 → zachytávám provoz do pcaps/${name}.pcap"
  # -U = packet-buffered (nic se neztratí při brzkém ukončení), -n = bez DNS
  $COMPOSE exec -d attacker tcpdump -i any -U -n -w "//pcaps/${name}.pcap" $CAP_FILTER >/dev/null 2>&1
  sleep 1   # ať tcpdump stihne naběhnout před útokem
}

stop_capture() {
  local name="$1"
  [ "${PCAP:-0}" = "1" ] || return 0
  sleep 1
  in_attacker pkill -f "tcpdump.*${name}.pcap" >/dev/null 2>&1 || in_attacker pkill tcpdump >/dev/null 2>&1 || true
  local sz
  sz="$(in_attacker sh -c "ls -l //pcaps/${name}.pcap 2>/dev/null | awk '{print \$5}'" 2>/dev/null | tr -d '\r')"
  [ -n "$sz" ] && say "uloženo pcaps/${name}.pcap (${sz} B)"
}

# --- Práce s alerty --------------------------------------------------------
# Počet řádků fast.log před útokem (0 když ještě neexistuje).
snapshot() { [ -f "$FASTLOG" ] && wc -l < "$FASTLOG" | tr -d ' ' || echo 0; }

# Vypíše alerty přibylé od $1 a shrne četnost podle SID.
show_new_alerts() {
  local before="$1" after new
  after="$(snapshot)"
  new=$(( after - before ))
  echo
  if [ "$new" -le 0 ]; then
    warn "Žádné nové alerty ve fast.log (celkem $after řádků)."
    warn "Pokud útok proběhl, buď pravidlo nesedí, nebo nebyl překročen práh detection_filter."
    return 0
  fi
  say "${G}Nové alerty: $new${N}"
  tail -n "$new" "$FASTLOG"
  echo
  say "Shrnutí podle SID:"
  tail -n "$new" "$FASTLOG" \
    | grep -oE '\[1:[0-9]+:[0-9]+\] [^]]*\[\*\*\]' \
    | sed -E 's/\[1:([0-9]+):[0-9]+\] (.*) \[\*\*\]/\1\t\2/' \
    | sort | uniq -c | sort -rn \
    | awk -F'\t' '{printf "   %s  (%s)\n", $1, $2}'
}

# --- Jednotlivé scénáře ----------------------------------------------------
scenario_scan() {
  say "svmap – sken ústředny $TARGET_IP"
  in_attacker sipvicious_svmap "$TARGET_IP" "$@" || true
  say "nmap -sU -p $TARGET_PORT – UDP sken portu SIP"
  in_attacker nmap -sU -p "$TARGET_PORT" --max-retries 1 "$TARGET_IP" || true
}

scenario_enum() {
  # --force: Asterisk vrací 401 i pro neexistující linku (anti-enumerace),
  # bez --force svwar po prvním pokusu skončí. S --force pošle REGISTER na
  # celý rozsah → vznikne dávka, na kterou cílí pravidlo 9000011.
  local range="-e1000-1099"
  [ "$#" -gt 0 ] && range=""
  say "svwar --force – enumerace linek (${range:-vlastní argumenty})"
  # shellcheck disable=SC2086
  in_attacker sipvicious_svwar --force $range "$@" "udp://$TARGET_IP:$TARGET_PORT" || true
}

scenario_bruteforce() {
  local ext="1001"
  say "svcrack – hádání hesla linky $ext (rozsah 1000-1300, správné heslo je 1234)"
  in_attacker sipvicious_svcrack -u"$ext" -r1000-1300 "$@" "udp://$TARGET_IP:$TARGET_PORT" || true
}

scenario_invite_flood() {
  say "sipp – záplava INVITE (rate 100/s, 500 volání) na linku 600"
  in_attacker sipp -sn uac -r 100 -m 500 -nd -recv_timeout 2000 \
    -s 600 "$TARGET_IP:$TARGET_PORT" "$@" || true
}

# Pozn.: cesty v kontejneru začínají "//" schválně – Git Bash (MSYS) na
# Windows by jinak "/attacks/..." přepsal na cestu na disku C:.
scenario_spit() {
  say "sipp – SPIT: INVITE na mnoho různých linek (scénář spit.xml)"
  in_attacker sipp -sf //attacks/sipp/spit.xml -inf //attacks/sipp/spit-targets.csv \
    -r 5 -m 30 -nd -recv_timeout 2000 \
    "$TARGET_IP:$TARGET_PORT" "$@" || true
}

scenario_normal() {
  say "sipp – legitimní provoz: registrace linky 1001 a hovor na echo 600"
  in_attacker sipp -sf //attacks/sipp/normal.xml -r 1 -m 3 -nd -recv_timeout 3000 \
    "$TARGET_IP:$TARGET_PORT" "$@" || true
}

# --- Dispatcher ------------------------------------------------------------
run_one() {
  local name="$1"; shift
  echo
  printf '%s\n' "${B}========== scénář: $name ==========${N}"
  # RESET=1 → před scénářem restartuje Suricatu a vyčistí tak stav počítadel
  # detection_filter. Jinak se okna prolínají mezi scénáři (např. INVITE flood
  # nafoukne počítadlo, které pak spustí alert i u následného „normal") a měření
  # není reprodukovatelné. Pro výsledkovou tabulku spouštěj s RESET=1.
  if [ "${RESET:-0}" = "1" ]; then
    say "RESET=1 → restartuji Suricatu (čištění stavu)…"
    $COMPOSE restart suricata >/dev/null 2>&1
    sleep "${RESET_WAIT:-6}"
  fi
  local before; before="$(snapshot)"
  start_capture "$name"
  case "$name" in
    scan)         scenario_scan "$@";;
    enum)         scenario_enum "$@";;
    bruteforce)   scenario_bruteforce "$@";;
    invite-flood) scenario_invite_flood "$@";;
    spit)         scenario_spit "$@";;
    normal)       scenario_normal "$@";;
    *) die "neznámý scénář: $name";;
  esac
  stop_capture "$name"
  say "čekám ${SETTLE}s na dopsání alertů…"
  sleep "$SETTLE"
  show_new_alerts "$before"
}

main() {
  [ "$#" -ge 1 ] || die "chybí scénář. Zkus: scan | enum | bruteforce | invite-flood | spit | normal | all"
  command -v docker >/dev/null || die "docker není v PATH."
  $COMPOSE ps --status running --format '{{.Name}}' 2>/dev/null | grep -q attacker \
    || die "kontejner 'attacker' neběží. Spusť nejdřív: (cd lab && docker compose up -d)"

  local scen="$1"; shift
  if [ "$scen" = "all" ]; then
    for s in scan enum bruteforce invite-flood spit; do run_one "$s"; done
  else
    run_one "$scen" "$@"
  fi
  echo
  say "Hotovo. Plné logy: $FASTLOG  a  $LAB_DIR/logs/eve.json"
}

main "$@"
