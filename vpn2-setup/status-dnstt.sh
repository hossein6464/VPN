#!/bin/bash
# VPN2 — Check DNSTT server status
# Usage: sudo bash vpn2-setup/status-dnstt.sh

echo "=== DNSTT Server Status ==="
echo ""

# Check systemd service
if command -v systemctl &>/dev/null; then
    if systemctl is-active --quiet dnstt-server; then
        echo "✅ DNSTT server is RUNNING"
        echo ""
        systemctl status dnstt-server --no-pager -l 2>/dev/null
    else
        echo "❌ DNSTT server is NOT running"
        echo ""
        echo "Start it with: sudo bash vpn2-setup/start-dnstt.sh"
        echo "Or re-run setup: sudo bash vpn2-setup/setup-dnstt-server.sh"
    fi
else
    echo "⚠️  systemctl not found — DNSTT requires a Linux system with systemd"
fi

echo ""

# Show config info
if [ -f /etc/dnstt/dnstt-server.conf ]; then
    echo "=== Configuration ==="
    source /etc/dnstt/dnstt-server.conf
    echo "  Nameserver: ${NS_SUBDOMAIN:-unknown}"
    echo "  MTU: ${MTU_VALUE:-unknown}"
    echo "  Mode: ${TUNNEL_MODE:-unknown}"
fi

# Show public key
if ls /etc/dnstt/*.pub 1>/dev/null 2>&1; then
    echo ""
    echo "=== Public Key ==="
    cat /etc/dnstt/*.pub
fi

# Show SSH users
DNSTT_STATE_DIR="$HOME/.dnstt-vpn"
if [ -f "$DNSTT_STATE_DIR/ssh-users.txt" ]; then
    echo ""
    echo "=== SSH Users ==="
    cat "$DNSTT_STATE_DIR/ssh-users.txt"
fi

echo ""
echo "=== Port 53 Status ==="
ss -ulnp | grep ':53 ' 2>/dev/null || echo "  Port 53 not bound (check iptables redirect)"

echo ""
echo "=== Recent Logs ==="
journalctl -u dnstt-server --no-pager -n 10 2>/dev/null || echo "  No logs available"
echo ""

