#!/bin/bash
# VPN3 — status of the multi-protocol server. Prints no secrets.

DIR="$(cd "$(dirname "$0")" && pwd)"
. "$DIR/lib.sh"

echo "=== Multi-protocol server ==="
if ! [ -f "$STATE_FILE" ]; then
    echo "❌ Not set up. Run: bash vpn3-setup/setup-multi.sh"
    exit 1
fi
. "$STATE_FILE"

if is_running; then
    ok "RUNNING (PID $(server_pid), sing-box $(sing-box version 2>/dev/null | awk 'NR==1 {print $3}'))"
else
    echo "❌ NOT running. Start with: bash vpn3-setup/start-multi.sh"
fi
if autostart_installed; then
    echo "   Start at boot: on"
elif ! is_wsl; then
    echo "   Start at boot: off (turn on: bash vpn3-setup/autostart-multi.sh on)"
fi

HOST=$(public_host)
echo ""
echo "Public address: $HOST    Local address: $(local_ip)"
if [ -f "$STATE_DIR/ddns.env" ]; then
    DDNS_NAME=$(awk -F'"' '/^DUCKDNS_DOMAIN=/ {print $2}' "$STATE_DIR/ddns.env")
    echo "Dynamic DNS: $DDNS_NAME.duckdns.org   last update: $(cat "$STATE_DIR/ddns.last" 2>/dev/null || echo never)"
else
    echo "Dynamic DNS: off (links break when your home IP changes; bash vpn3-setup/ddns-multi.sh setup)"
fi
if grep -q '^UPDATES_ON=1' "$STATE_DIR/updates.env" 2>/dev/null; then
    echo "Link updates: on   last check: $(cat "$STATE_DIR/updates.last" 2>/dev/null || echo never)"
else
    echo "Link updates: off (new links must be sent by hand; bash vpn3-setup/updates-multi.sh on)"
fi
if [ -f "$CLIENT_DIR/links.txt" ] && ! grep -q "@$HOST:" "$CLIENT_DIR/links.txt"; then
    warn "The public address changed since the links were made."
    echo "   Run: bash vpn3-setup/links-multi.sh   and send the new links."
fi

echo ""
echo "=== Paths ==="
echo "  1. VLESS+REALITY   tcp/$REALITY_PORT   (camouflage: $REALITY_SNI)"
echo "  2. VLESS+REALITY   tcp/$REALITY_ALT_PORT"
echo "  3. Hysteria2       udp/$H2_PORT"
echo "  4. Shadowsocks     tcp+udp/$SS_PORT   ($SS_METHOD)"

if is_running && command -v lsof >/dev/null 2>&1; then
    echo ""
    echo "=== Connected clients (TCP) ==="
    # Only connections coming in on a VPN port; the server's own outgoing connections
    # (traffic it carries for clients) are not clients.
    lsof -nP -a -p "$(server_pid)" -iTCP 2>/dev/null | grep ESTABLISHED | awk -v r="$REALITY_PORT" -v a="$REALITY_ALT_PORT" -v s="$SS_PORT" '
        { split($9, ends, "->"); lport = ends[1]; sub(/.*:/, "", lport)
          name = (lport == r) ? "REALITY" : (lport == a) ? "REALITY-alt" : (lport == s) ? "Shadowsocks" : ""
          if (name == "") next
          ip = ends[2]; sub(/:[0-9]+$/, "", ip); n[ip " via " name]++ }
        END { for (k in n) printf "  %-40s %d connection%s\n", k, n[k], (n[k] == 1 ? "" : "s") }' |
        sort | grep . || echo "  none over TCP right now"
    echo "  (Hysteria2 uses UDP and is not listed here)"
fi

echo ""
echo "=== Recent log ==="
tail -8 "$LOG_FILE" 2>/dev/null || echo "  (empty)"
echo ""
echo "Client files: $CLIENT_DIR"
