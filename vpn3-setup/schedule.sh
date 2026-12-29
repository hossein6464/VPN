#!/bin/bash
#
# VPN3 — runs a small script every 5 minutes and at boot. Sourced after lib.sh by ddns-multi.sh and
# updates-multi.sh. macOS: a launchd daemon; Linux: a systemd timer, or cron where there is no systemd.
#
# $1 is a short key ("ddns", "updates") that names the job on every system.
#

has_systemd() { command -v systemctl >/dev/null 2>&1 && [ -d /run/systemd/system ]; }

# schedule_install <key> <description> <script>
schedule_install() {
    local key="$1" desc="$2" script="$3"
    local label="com.sarv.$key" tag="# sarv-$key"
    if is_macos; then
        local plist target="/Library/LaunchDaemons/$label.plist"
        plist=$(mktemp)
        cat > "$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$label</string>
    <key>UserName</key><string>$(id -un)</string>
    <key>ProgramArguments</key>
    <array><string>/bin/sh</string><string>$script</string></array>
    <key>RunAtLoad</key><true/>
    <key>StartInterval</key><integer>300</integer>
</dict>
</plist>
EOF
        plutil -lint "$plist" >/dev/null || { rm -f "$plist"; fail "generated launchd file is invalid"; }
        sudo launchctl bootout "system/$label" 2>/dev/null
        sudo install -m 644 -o root -g wheel "$plist" "$target" || { rm -f "$plist"; fail "could not install $target"; }
        rm -f "$plist"
        sudo launchctl bootstrap system "$target" || fail "launchd could not load the updater"
    elif has_systemd; then
        local svc tmr
        svc=$(mktemp); tmr=$(mktemp)
        cat > "$svc" <<EOF
[Unit]
Description=Shabtab Home: $desc
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
User=$(id -un)
ExecStart=/bin/sh $script
EOF
        cat > "$tmr" <<EOF
[Unit]
Description=Shabtab Home: $desc every 5 minutes

[Timer]
OnBootSec=30s
OnUnitActiveSec=5min

[Install]
WantedBy=timers.target
EOF
        sudo install -m 644 "$svc" "/etc/systemd/system/sarv-$key.service" &&
            sudo install -m 644 "$tmr" "/etc/systemd/system/sarv-$key.timer" ||
            { rm -f "$svc" "$tmr"; fail "could not install the systemd timer"; }
        rm -f "$svc" "$tmr"
        sudo systemctl daemon-reload
        sudo systemctl enable --now "sarv-$key.timer" >/dev/null 2>&1 || fail "systemd could not start the timer"
    else
        command -v crontab >/dev/null 2>&1 || fail "No systemd and no cron: run '/bin/sh $script' every few minutes yourself"
        { crontab -l 2>/dev/null | grep -v "$tag"; echo "*/5 * * * * /bin/sh $script $tag"; } | crontab - ||
            fail "could not add the cron job"
    fi
}

# schedule_remove <key>
schedule_remove() {
    local key="$1"
    local label="com.sarv.$key" tag="# sarv-$key"
    if is_macos; then
        if [ -f "/Library/LaunchDaemons/$label.plist" ]; then
            sudo launchctl bootout "system/$label" 2>/dev/null
            sudo rm -f "/Library/LaunchDaemons/$label.plist"
        fi
    elif [ -f "/etc/systemd/system/sarv-$key.timer" ]; then
        sudo systemctl disable --now "sarv-$key.timer" >/dev/null 2>&1
        sudo rm -f "/etc/systemd/system/sarv-$key.service" "/etc/systemd/system/sarv-$key.timer"
        sudo systemctl daemon-reload
    fi
    if command -v crontab >/dev/null 2>&1 && crontab -l 2>/dev/null | grep -q "$tag"; then
        crontab -l 2>/dev/null | grep -v "$tag" | crontab -
    fi
}

# schedule_installed <key>
schedule_installed() {
    if is_macos; then [ -f "/Library/LaunchDaemons/com.sarv.$1.plist" ]
    elif [ -f "/etc/systemd/system/sarv-$1.timer" ]; then true
    else command -v crontab >/dev/null 2>&1 && crontab -l 2>/dev/null | grep -q "# sarv-$1"
    fi
}
