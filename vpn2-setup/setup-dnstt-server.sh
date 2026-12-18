#!/bin/bash
#
# VPN2 — DNSTT DNS Tunnel Server Setup
# Bypasses DPI censorship (Iran, China, etc.) by tunneling traffic through DNS queries.
#
# Requirements:
#   - A Linux server (VPS) with root access and port 53 UDP open
#   - A domain name with Cloudflare DNS (for A + NS records)
#   - NOT for macOS or WSL2 — needs a dedicated Linux VPS
#
# Usage: sudo bash vpn2-setup/setup-dnstt-server.sh
#

set -e

# ── Color codes ──
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

print_info()  { echo -e "${GREEN}[INFO]${NC} $1"; }
print_warn()  { echo -e "${YELLOW}[WARN]${NC} $1"; }
print_err()   { echo -e "${RED}[ERROR]${NC} $1"; }
print_ask()   { echo -ne "${BLUE}[?]${NC} $1"; }

# ── Pre-flight checks ──
if [[ $EUID -ne 0 ]]; then
    print_err "This script must be run as root (use sudo)"
    exit 1
fi

if [[ "$(uname)" == "Darwin" ]]; then
    print_err "DNSTT server requires Linux. This is macOS."
    echo "   You need a Linux VPS (Ubuntu/Debian recommended)."
    echo "   See DNSTT_SETUP.md for details."
    exit 1
fi

if grep -qi microsoft /proc/version 2>/dev/null; then
    print_warn "WSL2 detected. DNSTT may work here but a dedicated VPS is strongly recommended."
    print_ask "Continue anyway? (y/N): "
    read -r confirm
    [[ "$confirm" != "y" && "$confirm" != "Y" ]] && exit 0
fi

# ── Check if port 53 is available ──
if ss -ulnp | grep -q ':53 '; then
    print_warn "Port 53 is already in use (probably systemd-resolved)."
    print_info "The dnstt-deploy script will handle this, but be aware."
fi

echo ""
echo "=========================================="
echo "  VPN2 — DNSTT DNS Tunnel Server Setup"
echo "=========================================="
echo ""
echo "This will install DNSTT server using the bugfloyd/dnstt-deploy script."
echo ""
echo "BEFORE RUNNING THIS, make sure you have:"
echo "  1. A domain on Cloudflare (e.g., example.com)"
echo "  2. An A record pointing to this server's IP"
echo "     Example: dns.example.com → $(curl -4 -s --max-time 5 ifconfig.me 2>/dev/null || echo 'YOUR_SERVER_IP')"
echo "  3. An NS record pointing to the A record (short name, e.g., 'a')"
echo "     Example: a.example.com → dns.example.com"
echo ""
print_ask "Have you set up the DNS records? (y/N): "
read -r dns_ready
if [[ "$dns_ready" != "y" && "$dns_ready" != "Y" ]]; then
    echo ""
    echo "Please set up DNS records first. See DNSTT_SETUP.md for instructions."
    exit 0
fi

echo ""
print_info "Launching the dnstt-deploy script..."
print_info "When prompted:"
print_info "  - Enter your NS record domain (e.g., a.example.com)"
print_info "  - Keep MTU default (just press Enter)"
print_info "  - Choose SSH mode (option 2)"
echo ""
print_info "IMPORTANT: Save the public key that is displayed at the end!"
echo ""
print_ask "Press Enter to continue..."
read -r

# ── Run the dnstt-deploy script ──
bash <(curl -Ls https://raw.githubusercontent.com/bugfloyd/dnstt-deploy/main/dnstt-deploy.sh)

# ── Save state for our management scripts ──
DNSTT_STATE_DIR="$HOME/.dnstt-vpn"
mkdir -p "$DNSTT_STATE_DIR"

# Copy the public key if generated
if [ -f /etc/dnstt/*.pub ]; then
    cp /etc/dnstt/*.pub "$DNSTT_STATE_DIR/server.pub" 2>/dev/null
    print_info "Public key copied to $DNSTT_STATE_DIR/server.pub"
fi

# Save server IP
SERVER_IP=$(curl -4 -s --max-time 5 ifconfig.me 2>/dev/null || echo "UNKNOWN")
cat > "$DNSTT_STATE_DIR/dnstt.conf" <<EOF
# DNSTT VPN2 Configuration
# Generated on $(date)
SERVER_IP=$SERVER_IP
DNSTT_PORT=5300
SETUP_DATE=$(date -Iseconds)
EOF

echo ""
echo "=========================================="
echo "  ✅ DNSTT SERVER SETUP COMPLETE"
echo "=========================================="
echo ""
echo "Server IP: $SERVER_IP"
echo ""
echo "Next steps:"
echo "  1. Note the PUBLIC KEY displayed above"
echo "  2. Set up the Android client (NetMod VPN) — see DNSTT_SETUP.md"
echo "  3. Create an SSH user for the client to connect through"
echo ""
echo "To manage the server:"
echo "  sudo bash vpn2-setup/status-dnstt.sh   # Check status"
echo "  sudo bash vpn2-setup/stop-dnstt.sh     # Stop server"
echo "  sudo bash vpn2-setup/start-dnstt.sh    # Start server"
echo ""

