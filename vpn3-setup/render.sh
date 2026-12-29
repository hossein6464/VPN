#!/bin/bash
#
# VPN3 — renders the sing-box server config and the client bundle from state.env.
# Sourced after lib.sh + load_state.
#

render_server_config() {
    umask 077
    cat > "$SERVER_JSON" <<EOF
{
  "log": { "level": "warn", "timestamp": true },
  "inbounds": [
    {
      "type": "vless",
      "tag": "reality-main",
      "listen": "::",
      "listen_port": $REALITY_PORT,
      "users": [ { "name": "sarv", "uuid": "$VLESS_UUID", "flow": "xtls-rprx-vision" } ],
      "tls": {
        "enabled": true,
        "server_name": "$REALITY_SNI",
        "reality": {
          "enabled": true,
          "handshake": { "server": "$REALITY_SNI", "server_port": 443 },
          "private_key": "$REALITY_PRIVATE_KEY",
          "short_id": [ "$REALITY_SHORT_ID" ]
        }
      }
    },
    {
      "type": "vless",
      "tag": "reality-alt",
      "listen": "::",
      "listen_port": $REALITY_ALT_PORT,
      "users": [ { "name": "sarv", "uuid": "$VLESS_UUID", "flow": "xtls-rprx-vision" } ],
      "tls": {
        "enabled": true,
        "server_name": "$REALITY_SNI",
        "reality": {
          "enabled": true,
          "handshake": { "server": "$REALITY_SNI", "server_port": 443 },
          "private_key": "$REALITY_PRIVATE_KEY",
          "short_id": [ "$REALITY_SHORT_ID" ]
        }
      }
    },
    {
      "type": "hysteria2",
      "tag": "hysteria2",
      "listen": "::",
      "listen_port": $H2_PORT,
      "obfs": { "type": "salamander", "password": "$H2_OBFS_PASSWORD" },
      "users": [ { "name": "sarv", "password": "$H2_PASSWORD" } ],
      "tls": {
        "enabled": true,
        "alpn": [ "h3" ],
        "certificate_path": "$H2_CERT",
        "key_path": "$H2_KEY"
      }
    },
    {
      "type": "shadowsocks",
      "tag": "ss2022",
      "listen": "::",
      "listen_port": $SS_PORT,
      "method": "$SS_METHOD",
      "password": "$SS_PASSWORD"
    }
  ],
  "outbounds": [ { "type": "direct", "tag": "direct" } ],
  "route": {
    "rules": [
      { "ip_is_private": true, "action": "reject" }
    ]
  }
}
EOF
    sing-box check -c "$SERVER_JSON" || fail "Generated server config is invalid: $SERVER_JSON"
}

# Hex SHA-256 of the Hysteria2 certificate (DER), used for pinning in share links.
h2_cert_pin() {
    openssl x509 -in "$H2_CERT" -outform DER 2>/dev/null | openssl dgst -sha256 | awk '{print $NF}'
}

# Base64 SHA-256 of the certificate's public key: what sing-box clients (and Shabtab) pin.
h2_pubkey_pin() {
    openssl x509 -in "$H2_CERT" -pubkey -noout 2>/dev/null | openssl pkey -pubin -outform DER 2>/dev/null |
        openssl dgst -sha256 -binary | b64
}

# Prints the outbound list shared by the client profile and the loopback test.
# $1 = host clients dial.
client_outbounds_json() {
    local host="$1"
    cat <<EOF
    {
      "type": "vless", "tag": "reality-main",
      "server": "$host", "server_port": $REALITY_PORT,
      "uuid": "$VLESS_UUID", "flow": "xtls-rprx-vision",
      "tls": {
        "enabled": true, "server_name": "$REALITY_SNI",
        "utls": { "enabled": true, "fingerprint": "chrome" },
        "reality": { "enabled": true, "public_key": "$REALITY_PUBLIC_KEY", "short_id": "$REALITY_SHORT_ID" }
      }
    },
    {
      "type": "vless", "tag": "reality-alt",
      "server": "$host", "server_port": $REALITY_ALT_PORT,
      "uuid": "$VLESS_UUID", "flow": "xtls-rprx-vision",
      "tls": {
        "enabled": true, "server_name": "$REALITY_SNI",
        "utls": { "enabled": true, "fingerprint": "chrome" },
        "reality": { "enabled": true, "public_key": "$REALITY_PUBLIC_KEY", "short_id": "$REALITY_SHORT_ID" }
      }
    },
    {
      "type": "hysteria2", "tag": "hysteria2",
      "server": "$host", "server_port": $H2_PORT,
      "password": "$H2_PASSWORD",
      "obfs": { "type": "salamander", "password": "$H2_OBFS_PASSWORD" },
      "tls": {
        "enabled": true, "server_name": "$H2_SNI", "alpn": [ "h3" ],
        "certificate_public_key_sha256": [ "$(h2_pubkey_pin)" ]
      }
    },
    {
      "type": "shadowsocks", "tag": "ss2022",
      "server": "$host", "server_port": $SS_PORT,
      "method": "$SS_METHOD", "password": "$SS_PASSWORD"
    }
EOF
}

# The sarv:// line for the client links; empty while link updates are off. Read in a subshell so the
# secret does not leak into the calling script's variables.
updates_link() {
    [ -f "$STATE_DIR/updates.env" ] || return 0
    (
        # shellcheck disable=SC1091
        . "$STATE_DIR/updates.env"
        [ "${UPDATES_ON:-0}" = "1" ] || exit 0
        echo "sarv://updates?v=1&k=$UPDATES_SECRET&p=$UPDATES_PUB_SHA256&s=$(echo "$UPDATES_PLACES" | tr ' ' ',')"
    )
}

# Writes everything the person connecting needs into $CLIENT_DIR.
render_client_bundle() {
    local host="$1" name="${2:-Sarv}"
    umask 077
    mkdir -p "$CLIENT_DIR"

    local vless_q="encryption=none&flow=xtls-rprx-vision&security=reality&sni=$REALITY_SNI&fp=chrome&pbk=$REALITY_PUBLIC_KEY&sid=$REALITY_SHORT_ID&type=tcp&headerType=none"
    LINK_REALITY="vless://$VLESS_UUID@$host:$REALITY_PORT?$vless_q#$name-1-Reality"
    LINK_REALITY_ALT="vless://$VLESS_UUID@$host:$REALITY_ALT_PORT?$vless_q#$name-2-Reality-alt"
    LINK_H2="hysteria2://$(urlencode "$H2_PASSWORD")@$host:$H2_PORT/?obfs=salamander&obfs-password=$(urlencode "$H2_OBFS_PASSWORD")&sni=$H2_SNI&insecure=1&pinSHA256=$(h2_cert_pin)&pinPubSHA256=$(urlencode "$(h2_pubkey_pin)")#$name-3-Hysteria2"
    # SIP002 for 2022 ciphers: percent-encoded "method:password", not base64.
    LINK_SS="ss://$SS_METHOD:$(urlencode "$SS_PASSWORD")@$host:$SS_PORT#$name-4-Shadowsocks"

    printf '%s\n' "$LINK_REALITY" "$LINK_REALITY_ALT" "$LINK_H2" "$LINK_SS" > "$CLIENT_DIR/links.txt"
    # Link updates (updates-multi.sh): a fifth line that tells the Shabtab app where to look for newer
    # links. Other apps, and older app versions, skip it.
    local feed
    feed=$(updates_link)
    [ -n "$feed" ] && printf '%s\n' "$feed" >> "$CLIENT_DIR/links.txt"
    # "Subscription" form: base64 of the link list. Paste into v2rayNG / Hiddify / Streisand / V2Box.
    b64 < "$CLIENT_DIR/links.txt" > "$CLIENT_DIR/subscription.txt"

    # Full sing-box profile: one tap, picks whichever path works and fails over by itself.
    cat > "$CLIENT_DIR/sing-box-client.json" <<EOF
{
  "log": { "level": "warn" },
  "dns": {
    "servers": [
      { "type": "https", "tag": "dns-remote", "server": "1.1.1.1", "detour": "auto" },
      { "type": "local", "tag": "dns-local" }
    ],
    "final": "dns-remote",
    "strategy": "ipv4_only"
  },
  "inbounds": [
    {
      "type": "tun", "tag": "tun-in",
      "address": [ "172.19.0.1/30", "fdfe:dcba:9876::1/126" ],
      "mtu": 1400, "auto_route": true, "strict_route": true, "stack": "mixed"
    }
  ],
  "outbounds": [
    {
      "type": "urltest", "tag": "auto",
      "outbounds": [ "reality-main", "reality-alt", "hysteria2", "ss2022" ],
      "url": "https://www.gstatic.com/generate_204",
      "interval": "3m", "tolerance": 150, "interrupt_exist_connections": false
    },
    {
      "type": "selector", "tag": "manual",
      "outbounds": [ "auto", "reality-main", "reality-alt", "hysteria2", "ss2022" ],
      "default": "auto"
    },
$(client_outbounds_json "$host"),
    { "type": "direct", "tag": "direct" }
  ],
  "route": {
    "rules": [
      { "action": "sniff" },
      { "protocol": "dns", "action": "hijack-dns" },
      { "ip_is_private": true, "outbound": "direct" }
    ],
    "final": "manual",
    "auto_detect_interface": true,
    "default_domain_resolver": "dns-local"
  }
}
EOF
    sing-box check -c "$CLIENT_DIR/sing-box-client.json" ||
        warn "Client profile failed validation: $CLIENT_DIR/sing-box-client.json"

    if command -v qrencode >/dev/null 2>&1; then
        qrencode -o "$CLIENT_DIR/qr-1-reality.png" -s 6 "$LINK_REALITY"
        qrencode -o "$CLIENT_DIR/qr-2-reality-alt.png" -s 6 "$LINK_REALITY_ALT"
        qrencode -o "$CLIENT_DIR/qr-3-hysteria2.png" -s 6 "$LINK_H2"
        qrencode -o "$CLIENT_DIR/qr-4-shadowsocks.png" -s 6 "$LINK_SS"
    fi
}

print_client_summary() {
    local host="$1"
    echo "Address clients dial: $host"
    echo ""
    echo "Forward these ports on your router to this computer ($(local_ip)):"
    echo "  TCP $REALITY_PORT      VLESS + REALITY (main, the strongest path)"
    echo "  TCP $REALITY_ALT_PORT    VLESS + REALITY (alternate port)"
    echo "  UDP $H2_PORT    Hysteria2 (fast when the carrier lets UDP through)"
    echo "  TCP+UDP $SS_PORT  Shadowsocks 2022 (works with the current Shabtab app)"
    echo ""
    echo "Send to the person connecting (over Signal/WhatsApp, never SMS):"
    echo "  $CLIENT_DIR/links.txt             the links, one per path"
    echo "  $CLIENT_DIR/subscription.txt      the same links as one pasteable block"
    echo "  $CLIENT_DIR/sing-box-client.json  one profile with automatic failover"
    [ -f "$CLIENT_DIR/qr-1-reality.png" ] && echo "  $CLIENT_DIR/qr-*.png              QR codes of the links"
    echo ""
    echo "These files contain the server's secrets. Do not post them anywhere public."
}
