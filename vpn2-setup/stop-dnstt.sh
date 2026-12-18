#!/bin/bash
# VPN2 — Stop DNSTT server (systemd)
# Usage: sudo bash vpn2-setup/stop-dnstt.sh

if [[ $EUID -ne 0 ]]; then
    echo "❌ Run as root: sudo bash vpn2-setup/stop-dnstt.sh"
    exit 1
fi

if ! systemctl is-active --quiet dnstt-server; then
    echo "DNSTT server is not running"
    exit 0
fi

echo "Stopping DNSTT server..."
systemctl stop dnstt-server

if ! systemctl is-active --quiet dnstt-server; then
    echo "✅ DNSTT server stopped"
else
    echo "❌ Failed to stop DNSTT server"
    exit 1
fi

