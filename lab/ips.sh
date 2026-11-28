#!/usr/bin/env bash
# Přepínání laboratoře mezi IDS a IPS režimem Suricaty.
#
# IPS = inline přes NFQUEUE. Protože Suricata sdílí síťový namespace s
# Asteriskem (network_mode: service:asterisk) a vlastní image Suricaty nemá
# iptables, přidávají se pravidla NFQUEUE z kontejneru `asterisk` (má iptables
# i NET_ADMIN). Suricata se pak na frontu 0 napojí přepínačem `-q 0`.
#
# Použití (z adresáře lab/ nebo odkudkoli):
#   ./ips.sh on       # zapne IPS: iptables NFQUEUE + Suricata do -q 0
#   ./ips.sh off      # vrátí IDS: odebere iptables, Suricata zpět na -i eth0
#   ./ips.sh status   # ukáže aktuální režim a iptables pravidla

set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
COMPOSE="docker compose -f $SCRIPT_DIR/docker-compose.yml"
QNUM=0

if [ -t 1 ]; then B=$'\033[1m'; G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; N=$'\033[0m'; else B=; G=; Y=; R=; N=; fi
say()  { printf '%s\n' "${B}==>${N} $*"; }
die()  { printf '%s\n' "${R}CHYBA:${N} $*" >&2; exit 1; }

# iptables se spouští v namespace Asterisku (sdílí ho Suricata)
ipt() { $COMPOSE exec -T asterisk iptables "$@"; }

add_nfqueue() {
  # --queue-bypass: když na frontě nikdo neposlouchá (Suricata neběží),
  # pakety normálně projdou → laboratoř se neodřízne.
  ipt -I INPUT  -p udp --dport 5060 -j NFQUEUE --queue-num $QNUM --queue-bypass
  ipt -I OUTPUT -p udp --sport 5060 -j NFQUEUE --queue-num $QNUM --queue-bypass
}

del_nfqueue() {
  ipt -D INPUT  -p udp --dport 5060 -j NFQUEUE --queue-num $QNUM --queue-bypass 2>/dev/null
  ipt -D OUTPUT -p udp --sport 5060 -j NFQUEUE --queue-num $QNUM --queue-bypass 2>/dev/null
}

case "${1:-}" in
  on)
    $COMPOSE ps --status running --format '{{.Name}}' 2>/dev/null | grep -q asterisk \
      || die "laboratoř neběží (cd lab && docker compose up -d)"
    say "přidávám iptables NFQUEUE pravidla (udp/5060) v namespace Asterisku…"
    del_nfqueue                       # úklid případných starých
    add_nfqueue || die "iptables NFQUEUE selhalo – jádro možná nepodporuje NFQUEUE target."
    say "spouštím Suricatu v IPS režimu (-q $QNUM, DROP sada voip-ips.rules)…"
    SURICATA_MODE=IPS $COMPOSE up -d --force-recreate suricata >/dev/null 2>&1
    sleep 5
    $COMPOSE logs --since 20s suricata 2>&1 | grep -iE 'IPS|NFQUEUE|rules successfully|error' | tail -5
    say "${G}IPS zapnuto.${N} Zpět na IDS: ./ips.sh off"
    ;;
  off)
    say "odebírám iptables NFQUEUE pravidla…"
    del_nfqueue
    say "vracím Suricatu do IDS režimu (-i eth0)…"
    SURICATA_MODE=IDS $COMPOSE up -d --force-recreate suricata >/dev/null 2>&1
    sleep 5
    $COMPOSE logs --since 20s suricata 2>&1 | grep -iE 'IDS|rules successfully' | tail -3
    say "${G}IDS obnoveno.${N}"
    ;;
  status)
    say "režim Suricaty (z příkazu kontejneru):"
    $COMPOSE exec -T suricata sh -c 'cat /proc/1/cmdline 2>/dev/null | tr "\0" " "; echo' 2>/dev/null \
      | grep -qE '\-q 0' && echo "   IPS (inline, -q 0)" || echo "   IDS (-i eth0)"
    say "iptables v namespace Asterisku:"
    ipt -L INPUT  -n --line-numbers | grep -iE 'NFQUEUE|Chain' || true
    ipt -L OUTPUT -n --line-numbers | grep -iE 'NFQUEUE' || true
    ;;
  *)
    die "použití: ./ips.sh on|off|status"
    ;;
esac
