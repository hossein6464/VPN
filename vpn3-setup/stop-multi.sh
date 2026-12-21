#!/bin/bash
# VPN3 — stop the multi-protocol server. Only stops the server these scripts manage.
# With start-at-boot on, it stays stopped until the next boot or start-multi.sh.

DIR="$(cd "$(dirname "$0")" && pwd)"
. "$DIR/lib.sh"

if [ -f "$AWAKE_PID_FILE" ]; then
    kill "$(cat "$AWAKE_PID_FILE")" 2>/dev/null
    rm -f "$AWAKE_PID_FILE"
fi

if autostart_installed; then
    if is_macos; then
        sudo launchctl bootout "system/$SERVICE_LABEL" 2>/dev/null
    else
        sudo systemctl stop sarv-server
    fi
fi

PID=$(server_pid)
if [ -z "$PID" ]; then
    rm -f "$PID_FILE"
    autostart_installed && ok "Server stopped (starts again at the next boot)" || echo "Server was not running"
    exit 0
fi

kill "$PID" 2>/dev/null
for _ in 1 2 3 4 5; do
    kill -0 "$PID" 2>/dev/null || break
    sleep 1
done
kill -0 "$PID" 2>/dev/null && kill -9 "$PID" 2>/dev/null
ok "Server stopped (PID $PID)"
rm -f "$PID_FILE"
