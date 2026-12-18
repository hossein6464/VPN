#!/bin/bash
# VPN3 — stop the multi-protocol server. Only stops the process these scripts started.

DIR="$(cd "$(dirname "$0")" && pwd)"
. "$DIR/lib.sh"

if [ -f "$AWAKE_PID_FILE" ]; then
    kill "$(cat "$AWAKE_PID_FILE")" 2>/dev/null
    rm -f "$AWAKE_PID_FILE"
fi

if [ ! -f "$PID_FILE" ]; then
    echo "Server was not running"
    exit 0
fi

PID=$(cat "$PID_FILE")
if kill -0 "$PID" 2>/dev/null; then
    kill "$PID" 2>/dev/null
    for _ in 1 2 3 4 5; do
        kill -0 "$PID" 2>/dev/null || break
        sleep 1
    done
    kill -0 "$PID" 2>/dev/null && kill -9 "$PID" 2>/dev/null
    ok "Server stopped (PID $PID)"
else
    echo "Server was not running (stale PID $PID)"
fi
rm -f "$PID_FILE"
