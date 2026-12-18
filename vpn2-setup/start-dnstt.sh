#!/bin/bash
# VPN2 — Start DNSTT server (systemd)
# Usage: sudo bash vpn2-setup/start-dnstt.sh

if [[ $EUID -ne 0 ]]; then
    echo "❌ Run as root: sudo bash vpn2-setup/start-dnstt.sh"
    exit 1
fi

if systemctl is-active --quiet dnstt-server; then
    echo "⚠️  DNSTT server is already running"
    systemctl status dnstt-server --no-pager -l
    exit 0
fi

echo "Starting DNSTT server..."
systemctl start dnstt-server

if systemctl is-active --quiet dnstt-server; then
    echo "✅ DNSTT server started"
    systemctl status dnstt-server --no-pager -l
else
    echo "❌ Failed to start DNSTT server"
    journalctl -u dnstt-server --no-pager -n 20
    exit 1
fi

