#!/bin/bash
#
# VPN3 — multi-protocol server (sing-box) for macOS, Linux and WSL2.
#
# One engine, four independent ways in, so one blocked path does not cut the user off:
#   1. VLESS + REALITY on TCP 443        looks like a normal TLS 1.3 visit to a real website
#   2. VLESS + REALITY on a second port  same thing, for when 443 to this address is interfered with
#   3. Hysteria2 (UDP, obfuscated)       fastest on lossy links, when the carrier passes UDP
#   4. Shadowsocks 2022                  compatible with the current Sarv app
#
# Usage:
#   bash vpn3-setup/setup-multi.sh              first run generates secrets; later runs reuse them
#   SERVER_HOST=my.ddns.net bash vpn3-setup/setup-multi.sh    use a hostname instead of the raw IP
#   REALITY_SNI=www.example.com bash vpn3-setup/setup-multi.sh   change the camouflage website
#
# Idempotent: secrets and ports are kept in ~/.sarv-server/state.env.
#

DIR="$(cd "$(dirname "$0")" && pwd)"
. "$DIR/lib.sh"
. "$DIR/render.sh"

require_singbox
command -v openssl >/dev/null 2>&1 || fail "openssl is required"
command -v curl >/dev/null 2>&1 || fail "curl is required"

umask 077
mkdir -p "$STATE_DIR" "$CLIENT_DIR"

# Values passed on the command line override what is saved.
ENV_SERVER_HOST="${SERVER_HOST:-}"
ENV_REALITY_SNI="${REALITY_SNI:-}"

if [ -f "$STATE_FILE" ]; then
    . "$STATE_FILE"
    echo "Using existing secrets from $STATE_FILE"
else
    echo "Generating new secrets..."
    KEYPAIR=$(sing-box generate reality-keypair) || fail "could not generate REALITY keys"
    REALITY_PRIVATE_KEY=$(echo "$KEYPAIR" | awk '/PrivateKey/ {print $2}')
    REALITY_PUBLIC_KEY=$(echo "$KEYPAIR" | awk '/PublicKey/ {print $2}')
    REALITY_SHORT_ID=$(openssl rand -hex 8)
    VLESS_UUID=$(sing-box generate uuid)
    H2_PASSWORD=$(openssl rand -hex 16)
    H2_OBFS_PASSWORD=$(openssl rand -hex 16)
    SS_METHOD="2022-blake3-aes-128-gcm"
    SS_PASSWORD=$(openssl rand -base64 16)

    # 443 is where real TLS lives. macOS lets ordinary users bind it; Linux needs root.
    REALITY_PORT=443
    if ! is_macos && [ "$(id -u)" != "0" ]; then REALITY_PORT=8443; fi
    if tcp_port_busy "$REALITY_PORT"; then
        warn "TCP $REALITY_PORT is already in use on this computer; using 8443 for the main path."
        REALITY_PORT=8443
    fi
    REALITY_ALT_PORT=$(random_port)
    H2_PORT=$(random_port)
    SS_PORT=$(random_port)
    while [ "$H2_PORT" = "$REALITY_ALT_PORT" ]; do H2_PORT=$(random_port); done
    while [ "$SS_PORT" = "$REALITY_ALT_PORT" ] || [ "$SS_PORT" = "$H2_PORT" ]; do SS_PORT=$(random_port); done
    SERVER_HOST=""
    REALITY_SNI="www.speedtest.net"
    H2_SNI="www.bing.com"
fi

[ -n "$ENV_SERVER_HOST" ] && SERVER_HOST="$ENV_SERVER_HOST"
[ -n "$ENV_REALITY_SNI" ] && REALITY_SNI="$ENV_REALITY_SNI"

# The camouflage site must speak TLS 1.3, or REALITY cannot borrow its handshake.
if ! echo | openssl s_client -connect "$REALITY_SNI:443" -servername "$REALITY_SNI" -tls1_3 2>/dev/null | grep -q "TLSv1.3"; then
    fail "$REALITY_SNI did not complete a TLS 1.3 handshake from here. Pick another site: REALITY_SNI=www.example.com bash $0"
fi

cat > "$STATE_FILE" <<EOF
# Sarv multi-protocol server state. Generated; keep private.
SERVER_HOST="$SERVER_HOST"
REALITY_PORT=$REALITY_PORT
REALITY_ALT_PORT=$REALITY_ALT_PORT
REALITY_SNI="$REALITY_SNI"
REALITY_PRIVATE_KEY="$REALITY_PRIVATE_KEY"
REALITY_PUBLIC_KEY="$REALITY_PUBLIC_KEY"
REALITY_SHORT_ID="$REALITY_SHORT_ID"
VLESS_UUID="$VLESS_UUID"
H2_PORT=$H2_PORT
H2_SNI="$H2_SNI"
H2_PASSWORD="$H2_PASSWORD"
H2_OBFS_PASSWORD="$H2_OBFS_PASSWORD"
SS_PORT=$SS_PORT
SS_METHOD="$SS_METHOD"
SS_PASSWORD="$SS_PASSWORD"
EOF
chmod 600 "$STATE_FILE"

# Self-signed certificate for Hysteria2; clients pin it, so no domain or CA is needed.
if [ ! -f "$H2_CERT" ] || [ ! -f "$H2_KEY" ]; then
    CNF=$(mktemp)
    cat > "$CNF" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $H2_SNI
[ext]
subjectAltName = DNS:$H2_SNI
EOF
    openssl ecparam -genkey -name prime256v1 -noout -out "$H2_KEY" 2>/dev/null &&
    openssl req -new -x509 -key "$H2_KEY" -out "$H2_CERT" -days 3650 -config "$CNF" 2>/dev/null ||
        { rm -f "$CNF"; fail "could not create the Hysteria2 certificate"; }
    rm -f "$CNF"
    chmod 600 "$H2_KEY"
fi

render_server_config

bash "$DIR/stop-multi.sh" >/dev/null 2>&1
bash "$DIR/start-multi.sh" || exit 1

HOST=$(public_host)
render_client_bundle "$HOST"

echo ""
echo "=========================================="
echo "  ✅ MULTI-PROTOCOL SERVER IS READY"
echo "=========================================="
echo ""
print_client_summary "$HOST"
echo ""
if is_wsl; then
    WSL_IP=$(local_ip)
    echo "=== WINDOWS: run in PowerShell as Administrator ==="
    echo ""
    echo "Windows 11 (recommended, forwards TCP and UDP): turn on mirrored networking once."
    echo "  Add these two lines to %UserProfile%\\.wslconfig, then run: wsl --shutdown"
    echo "      [wsl2]"
    echo "      networkingMode=mirrored"
    echo "  Then allow inbound traffic to WSL:"
    echo "      Set-NetFirewallHyperVVMSetting -Name '{40E0AC32-46A5-438A-A0B2-2B479E8F2E90}' -DefaultInboundAction Allow"
    echo ""
    echo "Windows 10 (TCP only; Hysteria2 will not work, REALITY and Shadowsocks-TCP will):"
    for p in $REALITY_PORT $REALITY_ALT_PORT $SS_PORT; do
        echo "      netsh interface portproxy add v4tov4 listenport=$p listenaddress=0.0.0.0 connectport=$p connectaddress=$WSL_IP"
    done
    echo "  (the WSL address $WSL_IP changes after a reboot; re-run this script and repeat)"
    echo ""
    echo "Both: open the Windows firewall"
    echo "      netsh advfirewall firewall add rule name=\"Sarv TCP\" dir=in action=allow protocol=TCP localport=$REALITY_PORT,$REALITY_ALT_PORT,$SS_PORT"
    echo "      netsh advfirewall firewall add rule name=\"Sarv UDP\" dir=in action=allow protocol=UDP localport=$H2_PORT,$SS_PORT"
    echo ""
fi
echo "Check it end to end on this computer:  bash vpn3-setup/test-multi.sh"
echo "Status:                                bash vpn3-setup/status-multi.sh"
