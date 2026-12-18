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
    ok "RUNNING (PID $(cat "$PID_FILE"), sing-box $(sing-box version 2>/dev/null | awk 'NR==1 {print $3}'))"
else
    echo "❌ NOT running. Start with: bash vpn3-setup/start-multi.sh"
fi

HOST=$(public_host)
echo ""
echo "Public address: $HOST    Local address: $(local_ip)"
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
    lsof -nP -a -p "$(cat "$PID_FILE")" -iTCP 2>/dev/null | grep ESTABLISHED |
        awk '{print "  " $9}' | sort | uniq -c | head -20 | grep . || echo "  none right now"
fi

echo ""
echo "=== Recent log ==="
tail -8 "$LOG_FILE" 2>/dev/null || echo "  (empty)"
echo ""
echo "Client files: $CLIENT_DIR"
