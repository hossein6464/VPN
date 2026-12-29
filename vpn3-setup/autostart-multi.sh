#!/bin/bash
#
# VPN3 — start the server automatically when this computer boots, and restart it if it stops.
#
# Usage:
#   bash vpn3-setup/autostart-multi.sh on       install and start the service (asks for your password)
#   bash vpn3-setup/autostart-multi.sh off      remove it (the server stops)
#   bash vpn3-setup/autostart-multi.sh status
#
# macOS: a launchd daemon that runs as you, at boot, before anyone logs in. It keeps the Mac awake
#        while plugged in (closing a laptop lid still puts it to sleep).
# Linux: a systemd service that runs as you and may bind port 443, without running as root.
# Windows: use vpn3-setup/windows/ instead; it sets this up by itself.
#

DIR="$(cd "$(dirname "$0")" && pwd)"
. "$DIR/lib.sh"

if is_wsl; then
    fail "On Windows, use the native Windows setup instead: vpn3-setup/windows/Setup Shabtab Home.cmd"
fi

install_macos() {
    local bin plist
    bin=$(command -v sing-box)
    plist=$(mktemp)
    cat > "$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$SERVICE_LABEL</string>
    <key>UserName</key><string>$(id -un)</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/bin/caffeinate</string><string>-i</string><string>-s</string>
        <string>$bin</string><string>run</string><string>-c</string><string>$SERVER_JSON</string>
        <string>-D</string><string>$STATE_DIR</string><string>--disable-color</string>
    </array>
    <key>RunAtLoad</key><true/>
    <key>KeepAlive</key><true/>
    <key>ThrottleInterval</key><integer>10</integer>
    <key>StandardOutPath</key><string>$LOG_FILE</string>
    <key>StandardErrorPath</key><string>$LOG_FILE</string>
</dict>
</plist>
EOF
    plutil -lint "$plist" >/dev/null || { rm -f "$plist"; fail "generated launchd file is invalid"; }
    sudo install -m 644 -o root -g wheel "$plist" "$LAUNCHD_PLIST" || { rm -f "$plist"; fail "could not install $LAUNCHD_PLIST"; }
    rm -f "$plist"
}

install_linux() {
    command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ] ||
        fail "This Linux does not run systemd. Start the server from your init system: bash $DIR/start-multi.sh"
    local unit
    unit=$(mktemp)
    cat > "$unit" <<EOF
[Unit]
Description=Shabtab Home multi-protocol VPN server (sing-box)
After=network-online.target
Wants=network-online.target

[Service]
User=$(id -un)
ExecStart=$(command -v sing-box) run -c $SERVER_JSON -D $STATE_DIR --disable-color
Restart=always
RestartSec=5
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=true
StandardOutput=append:$LOG_FILE
StandardError=append:$LOG_FILE

[Install]
WantedBy=multi-user.target
EOF
    sudo install -m 644 "$unit" "$SYSTEMD_UNIT" || { rm -f "$unit"; fail "could not install $SYSTEMD_UNIT"; }
    rm -f "$unit"
    sudo systemctl daemon-reload
    sudo systemctl enable sarv-server >/dev/null 2>&1
}

case "${1:-status}" in
    on)
        require_singbox
        load_state
        [ -f "$SERVER_JSON" ] || fail "Run setup first: bash $DIR/setup-multi.sh"
        # Hand the process over: stop the one start-multi.sh launched, then let the service run it.
        bash "$DIR/stop-multi.sh" >/dev/null
        if is_macos; then install_macos; else install_linux; fi
        bash "$DIR/start-multi.sh" || exit 1
        ok "Start at boot is on. The server restarts by itself if it stops."
        is_macos && echo "   Keep the Mac plugged in; closing a laptop lid still puts it to sleep."
        ;;
    off)
        if ! autostart_installed; then echo "Start at boot is already off"; exit 0; fi
        bash "$DIR/stop-multi.sh" >/dev/null
        if is_macos; then
            sudo rm -f "$LAUNCHD_PLIST"
        else
            sudo systemctl disable sarv-server >/dev/null 2>&1
            sudo rm -f "$SYSTEMD_UNIT"
            sudo systemctl daemon-reload
        fi
        ok "Start at boot is off and the server is stopped. Start it by hand: bash $DIR/start-multi.sh"
        ;;
    status)
        if autostart_installed; then echo "Start at boot: on"; else echo "Start at boot: off"; fi
        if is_running; then echo "Server: running (PID $(server_pid))"; else echo "Server: not running"; fi
        ;;
    *)
        echo "Usage: bash $0 on|off|status"; exit 1 ;;
esac
