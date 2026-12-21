#!/bin/bash
# VPN3 — start the multi-protocol server (config must exist; run setup-multi.sh first).
# When start-at-boot is on (autostart-multi.sh), this asks the service manager to (re)start it.

DIR="$(cd "$(dirname "$0")" && pwd)"
. "$DIR/lib.sh"
. "$DIR/render.sh"

require_singbox
load_state

if is_running && ! autostart_installed; then
    warn "Server is already running (PID $(server_pid))"
    exit 0
fi

# Rebuild from state so an edited state.env or a sing-box upgrade is always picked up.
render_server_config

# Keep the log from growing without bound across restarts.
if [ -f "$LOG_FILE" ] && [ "$(wc -c < "$LOG_FILE")" -gt 5000000 ]; then
    mv "$LOG_FILE" "$LOG_FILE.old"
fi

if autostart_installed; then
    if is_macos; then
        sudo launchctl bootstrap system "$LAUNCHD_PLIST" 2>/dev/null
        sudo launchctl kickstart -k "system/$SERVICE_LABEL" || fail "launchd could not start the server"
    else
        sudo systemctl restart sarv-server || fail "systemd could not start the server"
    fi
else
    ensure_low_port_ok "$REALITY_PORT"
    nohup sing-box run -c "$SERVER_JSON" -D "$STATE_DIR" >> "$LOG_FILE" 2>&1 &
    echo $! > "$PID_FILE"
fi
sleep 2

if ! is_running; then
    rm -f "$PID_FILE"
    echo "❌ Server failed to start. Last log lines:" >&2
    tail -15 "$LOG_FILE" >&2
    exit 1
fi

# A sleeping Mac is an unreachable server: hold it awake for as long as the server runs.
# (The start-at-boot service does this by itself.)
if is_macos && ! autostart_installed && command -v caffeinate >/dev/null 2>&1; then
    nohup caffeinate -i -s -w "$(server_pid)" >/dev/null 2>&1 &
    echo $! > "$AWAKE_PID_FILE"
fi

ok "Server started (PID $(server_pid)): REALITY tcp/$REALITY_PORT + tcp/$REALITY_ALT_PORT, Hysteria2 udp/$H2_PORT, Shadowsocks $SS_PORT"
