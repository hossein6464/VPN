#!/bin/bash
#
# VPN3 — rebuild the client links and profile (after the public IP changed, or to print them again).
#
# Usage:
#   bash vpn3-setup/links-multi.sh                 use the detected public IP (or saved SERVER_HOST)
#   bash vpn3-setup/links-multi.sh my.ddns.net     dial this address instead
#   bash vpn3-setup/links-multi.sh --show          also print the links (they contain secrets)
#

DIR="$(cd "$(dirname "$0")" && pwd)"
. "$DIR/lib.sh"
. "$DIR/render.sh"

require_singbox
load_state

SHOW=0
HOST=""
for arg in "$@"; do
    case "$arg" in
        --show) SHOW=1 ;;
        *) HOST="$arg" ;;
    esac
done
[ -n "$HOST" ] || HOST=$(public_host)
[ "$HOST" = "YOUR_PUBLIC_IP" ] && warn "Could not detect the public IP; links contain a placeholder."

render_client_bundle "$HOST"
print_client_summary "$HOST"

if [ "$SHOW" = "1" ]; then
    echo ""
    cat "$CLIENT_DIR/links.txt"
    if command -v qrencode >/dev/null 2>&1; then
        echo ""
        echo "Main path (VLESS + REALITY):"
        qrencode -t ANSIUTF8 "$LINK_REALITY"
    fi
fi
