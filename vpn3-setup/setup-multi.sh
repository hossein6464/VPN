#!/bin/bash
#
# VPN3 — multi-protocol server (sing-box) for macOS and Linux. Windows: vpn3-setup/windows/.
#
# One engine, four independent ways in, so one blocked path does not cut the user off:
#   1. VLESS + REALITY on TCP 443        looks like a normal TLS 1.3 visit to a real website
#   2. VLESS + REALITY on a second port  same thing, for when 443 to this address is interfered with
#   3. Hysteria2 (UDP, obfuscated)       fastest on lossy links, when the carrier passes UDP
#   4. Shadowsocks 2022                  compatible with the current Shabtab app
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

    # 443 is where real TLS lives (on Linux, start-multi.sh grants sing-box the right to bind it).
    REALITY_PORT=443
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
# Shabtab Home multi-protocol server state. Generated; keep private.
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
    warn "On Windows, the native setup is simpler and more reliable than WSL:"
    echo "   double-click vpn3-setup\\windows\\Setup Shabtab Home.cmd"
    echo "   It installs sing-box for Windows, opens the firewall, starts at boot, and carries all four"
    echo "   paths (WSL on Windows 10 cannot forward UDP, so Hysteria2 would not work)."
    echo "   To keep these links, it imports this server's secrets: copy ~/.sarv-server to"
    echo "   C:\\Users\\<you>\\.sarv-server first. Then stop this one: bash vpn3-setup/stop-multi.sh"
    echo ""
elif ! autostart_installed && [ -t 0 ]; then
    read -r -p "Start the server automatically when this computer boots? [Y/n] " ANSWER
    case "$ANSWER" in
        ""|[Yy]*) bash "$DIR/autostart-multi.sh" on; echo "" ;;
        *) echo "Turn it on later with: bash vpn3-setup/autostart-multi.sh on"; echo "" ;;
    esac
fi
echo "Check it end to end on this computer:  bash vpn3-setup/test-multi.sh"
echo "Status:                                bash vpn3-setup/status-multi.sh"
