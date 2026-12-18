#!/bin/bash
#
# VPN3 — shared helpers for the multi-protocol sing-box server.
# Sourced by the other scripts in this folder; not meant to be run directly.
#
# State lives in ~/.sarv-server/ (never in the repo):
#   state.env          generated secrets and ports (chmod 600)
#   server.json        sing-box server config (rebuilt from state.env)
#   h2-cert.pem/.key   self-signed certificate for Hysteria2
#   sing-box.pid/.log  runtime
#   client/            everything you send to the person connecting
#

STATE_DIR="${SARV_STATE_DIR:-$HOME/.sarv-server}"
STATE_FILE="$STATE_DIR/state.env"
SERVER_JSON="$STATE_DIR/server.json"
PID_FILE="$STATE_DIR/sing-box.pid"
AWAKE_PID_FILE="$STATE_DIR/caffeinate.pid"
LOG_FILE="$STATE_DIR/sing-box.log"
CLIENT_DIR="$STATE_DIR/client"
H2_CERT="$STATE_DIR/h2-cert.pem"
H2_KEY="$STATE_DIR/h2-key.pem"

ok()   { echo "✅ $*"; }
warn() { echo "⚠️  $*"; }
fail() { echo "❌ $*" >&2; exit 1; }

is_macos() { [ "$(uname)" = "Darwin" ]; }
is_wsl()   { grep -qi microsoft /proc/version 2>/dev/null; }

require_singbox() {
    command -v sing-box >/dev/null 2>&1 && return 0
    echo "sing-box is not installed. Installing..."
    if is_macos; then
        command -v brew >/dev/null 2>&1 || fail "Homebrew is required: https://brew.sh"
        brew install sing-box || fail "brew install sing-box failed"
    elif command -v apt-get >/dev/null 2>&1; then
        # Official SagerNet apt repository (https://sing-box.sagernet.org/installation/package-manager/)
        sudo mkdir -p /etc/apt/keyrings &&
        sudo curl -fsSL https://sing-box.app/gpg.key -o /etc/apt/keyrings/sagernet.asc &&
        sudo chmod a+r /etc/apt/keyrings/sagernet.asc &&
        printf 'Types: deb\nURIs: https://deb.sagernet.org/\nSuites: *\nComponents: *\nEnabled: yes\nSigned-By: /etc/apt/keyrings/sagernet.asc\n' |
            sudo tee /etc/apt/sources.list.d/sagernet.sources >/dev/null &&
        sudo apt-get update && sudo apt-get install -y sing-box || fail "apt install sing-box failed"
        # The package enables a system service we do not use; these scripts run their own instance.
        sudo systemctl disable --now sing-box >/dev/null 2>&1 || true
    else
        fail "Install sing-box manually: https://sing-box.sagernet.org/installation/package-manager/"
    fi
    command -v sing-box >/dev/null 2>&1 || fail "sing-box still not found after install"
}

load_state() {
    [ -f "$STATE_FILE" ] || fail "No server state found. Run: bash vpn3-setup/setup-multi.sh"
    # shellcheck disable=SC1090
    . "$STATE_FILE"
}

# Public address clients dial. SERVER_HOST in state.env (a DDNS name) wins over IP detection.
public_host() {
    if [ -n "${SERVER_HOST:-}" ]; then echo "$SERVER_HOST"; return; fi
    local ip
    ip=$(curl -4 -fsS --max-time 6 https://api.ipify.org 2>/dev/null ||
         curl -4 -fsS --max-time 6 https://ifconfig.me 2>/dev/null)
    echo "${ip:-YOUR_PUBLIC_IP}"
}

local_ip() {
    if is_macos; then
        ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || echo "YOUR_LOCAL_IP"
    else
        hostname -I 2>/dev/null | awk '{print $1}'
    fi
}

is_running() {
    [ -f "$PID_FILE" ] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null
}

# True when something is already listening on TCP port $1.
tcp_port_busy() {
    if command -v lsof >/dev/null 2>&1; then
        lsof -nP -iTCP:"$1" -sTCP:LISTEN >/dev/null 2>&1
    else
        ss -tln 2>/dev/null | grep -q ":$1 "
    fi
}

random_port() { echo $(( (RANDOM % 20000) + 20000 )); }

# URL-encode $1 (enough for base64 secrets and names).
urlencode() {
    local s="$1" out="" c i
    for (( i = 0; i < ${#s}; i++ )); do
        c="${s:$i:1}"
        case "$c" in
            [a-zA-Z0-9.~_-]) out="$out$c" ;;
            *) out="$out$(printf '%%%02X' "'$c")" ;;
        esac
    done
    echo "$out"
}

b64() { base64 | tr -d '\n'; }
