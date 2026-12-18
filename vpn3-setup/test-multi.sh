#!/bin/bash
#
# VPN3 — end-to-end check on this computer: a temporary sing-box client connects to the running
# server over loopback through each of the four paths and fetches a page.
#
# This proves the server, keys and client profile agree. It cannot prove the router forwards
# the ports or that a path gets through from Iran; only a test from outside can.
#

DIR="$(cd "$(dirname "$0")" && pwd)"
. "$DIR/lib.sh"
. "$DIR/render.sh"

require_singbox
load_state
is_running || fail "Server is not running. Start it: bash vpn3-setup/start-multi.sh"

WORK=$(mktemp -d)
BASE=$(( (RANDOM % 1000) + 31000 ))
TAGS="reality-main reality-alt hysteria2 ss2022"

{
    echo '{ "log": { "level": "error" }, "inbounds": ['
    i=0
    for tag in $TAGS; do
        [ $i -gt 0 ] && echo ','
        echo "  { \"type\": \"mixed\", \"tag\": \"in-$tag\", \"listen\": \"127.0.0.1\", \"listen_port\": $((BASE + i)) }"
        i=$((i + 1))
    done
    echo '], "outbounds": ['
    client_outbounds_json "127.0.0.1"
    echo '], "route": { "rules": ['
    i=0
    for tag in $TAGS; do
        [ $i -gt 0 ] && echo ','
        echo "  { \"inbound\": \"in-$tag\", \"outbound\": \"$tag\" }"
        i=$((i + 1))
    done
    echo '] } }'
} > "$WORK/client.json"

sing-box check -c "$WORK/client.json" || { rm -rf "$WORK"; fail "test client config invalid"; }
sing-box run -c "$WORK/client.json" -D "$WORK" > "$WORK/client.log" 2>&1 &
CLIENT_PID=$!
trap 'kill $CLIENT_PID 2>/dev/null; rm -rf "$WORK"' EXIT
sleep 2

echo "=== Loopback test through each path ==="
FAILED=0
i=0
for tag in $TAGS; do
    CODE=$(curl -s -o /dev/null -w '%{http_code}' --max-time 15 \
        -x "socks5h://127.0.0.1:$((BASE + i))" https://www.gstatic.com/generate_204)
    if [ "$CODE" = "204" ]; then
        ok "$tag"
    else
        echo "❌ $tag (HTTP $CODE)"
        FAILED=$((FAILED + 1))
    fi
    i=$((i + 1))
done

# The server must refuse to reach this home network on behalf of a client.
LAN_GW=$( (is_macos && route -n get default 2>/dev/null | awk '/gateway/ {print $2}') ||
          ip route show default 2>/dev/null | awk '{print $3; exit}')
if [ -n "$LAN_GW" ]; then
    CODE=$(curl -s -o /dev/null -w '%{http_code}' --max-time 6 -x "socks5h://127.0.0.1:$BASE" "http://$LAN_GW/")
    if [ "$CODE" = "000" ]; then
        ok "home network ($LAN_GW) is not reachable through the VPN"
    else
        echo "❌ home network ($LAN_GW) answered through the VPN (HTTP $CODE)"
        FAILED=$((FAILED + 1))
    fi
fi

if [ "$FAILED" -gt 0 ]; then
    echo ""
    echo "--- client log ---"; tail -20 "$WORK/client.log"
    echo "--- server log ---"; tail -20 "$LOG_FILE"
    exit 1
fi
echo ""
echo "All paths work locally. Next: forward the ports on the router, then test from outside."
