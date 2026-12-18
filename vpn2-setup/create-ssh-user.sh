#!/bin/bash
#
# VPN2 — Create SSH user for DNSTT tunnel clients
# Run on the server after setup-dnstt-server.sh
#
# Usage: sudo bash vpn2-setup/create-ssh-user.sh
#

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

print_info()  { echo -e "${GREEN}[INFO]${NC} $1"; }
print_warn()  { echo -e "${YELLOW}[WARN]${NC} $1"; }
print_err()   { echo -e "${RED}[ERROR]${NC} $1"; }
print_ask()   { echo -ne "${BLUE}[?]${NC} $1"; }

if [[ $EUID -ne 0 ]]; then
    print_err "Run as root: sudo bash vpn2-setup/create-ssh-user.sh"
    exit 1
fi

DNSTT_STATE_DIR="$HOME/.dnstt-vpn"

echo ""
echo "=========================================="
echo "  VPN2 — Create SSH User for DNSTT Client"
echo "=========================================="
echo ""

# Ask for username
print_ask "Enter username for VPN client (e.g., vpnuser): "
read -r VPN_USER

if [[ -z "$VPN_USER" ]]; then
    print_err "Username cannot be empty"
    exit 1
fi

# Check if user already exists
if id "$VPN_USER" &>/dev/null; then
    print_warn "User '$VPN_USER' already exists."
    print_ask "Reset password? (y/N): "
    read -r reset_pw
    if [[ "$reset_pw" == "y" || "$reset_pw" == "Y" ]]; then
        passwd "$VPN_USER"
        print_info "Password updated for '$VPN_USER'"
    fi
else
    # Create user
    useradd -m -s /bin/bash "$VPN_USER"
    print_info "User '$VPN_USER' created."
    echo ""
    echo "Set a password for '$VPN_USER':"
    passwd "$VPN_USER"
fi

# Ensure SSH password auth is enabled
if grep -q "^PasswordAuthentication no" /etc/ssh/sshd_config 2>/dev/null; then
    print_warn "SSH password authentication is disabled. Enabling it..."
    sed -i 's/^PasswordAuthentication no/PasswordAuthentication yes/' /etc/ssh/sshd_config
    systemctl restart sshd 2>/dev/null || systemctl restart ssh 2>/dev/null
    print_info "SSH restarted with password authentication enabled"
fi

# Save credentials info (without password — that's only in /etc/shadow)
mkdir -p "$DNSTT_STATE_DIR"
echo "$VPN_USER" >> "$DNSTT_STATE_DIR/ssh-users.txt"
sort -u "$DNSTT_STATE_DIR/ssh-users.txt" -o "$DNSTT_STATE_DIR/ssh-users.txt"

# Get server info
SERVER_IP=$(curl -4 -s --max-time 5 ifconfig.me 2>/dev/null || echo "YOUR_SERVER_IP")
SSH_PORT=$(ss -tlnp | grep sshd | awk '{print $4}' | grep -oP ':\K[0-9]+' | head -1)
SSH_PORT=${SSH_PORT:-22}

# Show public key if available
PUB_KEY=""
if [ -f "$DNSTT_STATE_DIR/server.pub" ]; then
    PUB_KEY=$(cat "$DNSTT_STATE_DIR/server.pub")
elif ls /etc/dnstt/*.pub 1>/dev/null 2>&1; then
    PUB_KEY=$(cat /etc/dnstt/*.pub)
fi

# Load NS domain from config
NS_DOMAIN=""
if [ -f /etc/dnstt/dnstt-server.conf ]; then
    source /etc/dnstt/dnstt-server.conf
    NS_DOMAIN="$NS_SUBDOMAIN"
fi

echo ""
echo "=========================================="
echo "  ✅ SSH User Ready for DNSTT Client"
echo "=========================================="
echo ""
echo "Give these details to the person connecting:"
echo ""
echo "  Username:   $VPN_USER"
echo "  Password:   (the password you just set)"
echo "  Server IP:  $SERVER_IP"
if [[ -n "$NS_DOMAIN" ]]; then
    echo "  Nameserver: $NS_DOMAIN"
fi
if [[ -n "$PUB_KEY" ]]; then
    echo "  Public Key: $PUB_KEY"
fi
echo ""
echo "They need these for the NetMod VPN app (DNSTT + SSH mode)."
echo "See DNSTT_SETUP.md for client setup instructions."
echo ""

