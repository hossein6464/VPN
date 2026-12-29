<img src="assets/shabtab-home.png" width="112" alt="A firefly in a house">

# Shabtab Home

The server half of **Shabtab** (شب‌تاب, "firefly"): a small light that shows best in the dark. It was
called Sarv until December 2026, and folders, `sarv://` links and Windows task names still use that name.


A self-hosted VPN server for getting a family member past internet censorship. Runs natively on
Windows, macOS or Linux. Three setups live here:

| Setup | Folder | Use it when |
|-------|--------|-------------|
| **VPN3: multi-protocol (sing-box)** | `vpn3-setup/` | **Start here for Iran.** VLESS + REALITY, Hysteria2 and Shadowsocks 2022 from one server, with automatic failover in the client. See [MULTI_SETUP.md](MULTI_SETUP.md). |
| VPN1: plain Shadowsocks | `vpn-setup/` | Countries with light filtering. Plain Shadowsocks is *not* disguised as HTTPS; filters like Iran's and China's detect and drop it. |
| VPN2: DNSTT DNS tunnel | `vpn2-setup/` | A slow spare for when ordinary connections are cut. Needs a rented Linux server and a domain. |

Step-by-step guides: **[Windows](SETUP_WINDOWS.md)** · **[macOS](SETUP_MACOS.md)** ·
**[Linux](SETUP_LINUX.md)**. In short, on Windows double-click
`vpn3-setup\windows\Setup Shabtab Home.cmd`; on macOS or Linux:

```bash
bash vpn3-setup/setup-multi.sh     # recommended
```

The person connecting uses the Shabtab Android app (separate repository) or any client that reads
`vless://`, `hysteria2://` and `ss://` links. A Persian guide for them is in
[CLIENT_GUIDE.fa.md](CLIENT_GUIDE.fa.md).

The rest of this file documents VPN1.

---

## 🖥️ Server Setup

### Prerequisites

| Platform | Install command |
|----------|----------------|
| **macOS** | `brew install shadowsocks-libev` |
| **Ubuntu / Debian** | `sudo apt update && sudo apt install -y shadowsocks-libev` |
| **Fedora / RHEL** | `sudo dnf install -y shadowsocks-libev` |
| **Arch** | `sudo pacman -S shadowsocks-libev` |
| **Windows** | Use [WSL2](https://learn.microsoft.com/en-us/windows/wsl/install), then follow the Ubuntu instructions |

### Quick Start (macOS)

```bash
bash vpn-setup/setup-vpn.sh
```

This will:
1. Generate a random port and password (or reuse existing config from `~/.shadowsocks-vpn/`)
2. Start `ss-server` natively
3. Print connection info and an `ss://` link to share with clients

### Quick Start (Linux)

```bash
# Generate a password and pick a port
SS_PORT=443
SS_PASS=$(openssl rand -base64 16 | tr -d '=+/' | head -c 16)

# Start ss-server
ss-server \
    -s 0.0.0.0 \
    -p "$SS_PORT" \
    -k "$SS_PASS" \
    -m chacha20-ietf-poly1305 \
    -d 8.8.8.8,8.8.4.4 \
    -u \
    --fast-open
```

### Quick Start (Windows via WSL)

> 📖 **New to this?** Follow the **[complete Windows step-by-step guide](WINDOWS_SETUP.md)** — covers everything from scratch.

1. Install WSL2: `wsl --install -d Ubuntu` (in PowerShell as Admin, then reboot)
2. Open Ubuntu terminal and navigate to the cloned project
3. Run:
   ```bash
   bash vpn-setup/setup-vpn-windows.sh
   ```
4. Copy-paste the PowerShell commands it prints (as Admin) to open the firewall
5. Forward the port on your router

### Port Forwarding (All Platforms)

Forward the chosen port (TCP + UDP) on your router to your machine's local IP:

1. Find your local IP:
   - macOS: `ipconfig getifaddr en0`
   - Linux: `hostname -I | awk '{print $1}'`
   - Windows: `ipconfig` → look for IPv4 under your adapter
2. Log into your router admin panel and add a port forwarding rule

### Firewall

| Platform | Action |
|----------|--------|
| **macOS** | System Settings → Network → Firewall → turn off or add exception |
| **Linux** | `sudo ufw allow YOUR_PORT` (if using ufw) |
| **Windows** | See PowerShell commands above |

---

## 📱 Client Setup (Android / iOS / Desktop)

### Option A: v2rayNG (Android — recommended)

1. Install [v2rayNG](https://github.com/2dust/v2rayNG/releases) (or from Google Play)
2. Tap **➕** → **"Type manually [Shadowsocks]"**
3. Enter your server IP, port, password, and method `chacha20-ietf-poly1305`
4. Save → tap **▶** to connect

### Option B: Shadowrocket (iOS)

1. Install [Shadowrocket](https://apps.apple.com/us/app/shadowrocket/id932747118) from App Store
2. Add server with your connection details

### Option C: Import ss:// link

The setup script generates an `ss://` link. Paste it into any Shadowsocks-compatible client to auto-configure.

Format: `ss://BASE64(method:password)@host:port#name`

### Option D: Desktop clients

| Platform | Client |
|----------|--------|
| macOS | [ShadowsocksX-NG](https://github.com/shadowsocks/ShadowsocksX-NG/releases) |
| Windows | [Shadowsocks-windows](https://github.com/shadowsocks/shadowsocks-windows/releases) |
| Linux | `ss-local` (bundled with `shadowsocks-libev`) |

---

## 🌐 VPN2: DNSTT DNS Tunnel (for Iran / censored networks)

Shadowsocks is blocked by DPI in countries like Iran. **DNSTT** tunnels traffic through DNS queries, which bypasses DPI completely.

> 📖 **Full guide**: [DNSTT_SETUP.md](DNSTT_SETUP.md)

**Requirements**: Linux VPS + domain name + Cloudflare DNS

```bash
# On your Linux VPS:
sudo bash vpn2-setup/setup-dnstt-server.sh    # Install & configure DNSTT
sudo bash vpn2-setup/create-ssh-user.sh        # Create SSH user for clients
sudo bash vpn2-setup/status-dnstt.sh           # Check status
```

**Client**: NetMod VPN app (Android) with DNSTT + SSH mode.

---

## 🧪 Testing

### End-to-end test (on the server machine)

```bash
bash vpn-setup/test-native.sh
```

Starts a local `ss-server` + `ss-local`, curls through the SOCKS5 proxy, and verifies connectivity.

### Manual test with ss-local

```bash
ss-local -s YOUR_SERVER_IP -p YOUR_PORT -l 1080 -k "YOUR_PASSWORD" -m "chacha20-ietf-poly1305"

# In another terminal:
curl -x socks5h://127.0.0.1:1080 http://ifconfig.me
# Should print your server's public IP
```

---

## 🔧 Managing the Server

```bash
bash vpn-setup/setup-vpn.sh     # Start / restart server
```

Server config is persisted at `~/.shadowsocks-vpn/`:

| File | Content |
|------|---------|
| `server.conf` | Port and password |
| `ss-server.pid` | Process ID |
| `ss-server.log` | Server logs |
| `connection-info.txt` | Generated connection details & ss:// links |

View logs:
```bash
tail -f ~/.shadowsocks-vpn/ss-server.log
```

---

## 🏗️ Project Structure

```
├── vpn-setup/                 # VPN1: Shadowsocks server scripts
│   ├── setup-vpn.sh            # Setup for macOS / Linux
│   ├── setup-vpn-windows.sh    # Setup for Windows (WSL2)
│   ├── start-vpn.sh            # Start the server
│   ├── stop-vpn.sh             # Stop the server
│   ├── status-vpn.sh           # Check server status + connections
│   └── test-native.sh          # End-to-end connectivity test
├── vpn2-setup/                # VPN2: DNSTT DNS tunnel scripts (for Iran)
│   ├── setup-dnstt-server.sh   # Install DNSTT on a Linux VPS
│   ├── create-ssh-user.sh      # Create SSH user for clients
│   ├── start-dnstt.sh          # Start DNSTT server
│   ├── stop-dnstt.sh           # Stop DNSTT server
│   └── status-dnstt.sh         # Check DNSTT status
├── app/                        # Kotlin/JVM module (future Android client)
├── utils/                      # Shared Kotlin utilities module
├── buildSrc/                   # Gradle convention plugins
├── DNSTT_SETUP.md              # Complete DNSTT setup guide
└── gradle/libs.versions.toml   # Dependency version catalog
```

### Kotlin/Gradle Build

```bash
./gradlew build          # Build all modules
./gradlew :app:run       # Run the JVM app
./gradlew :utils:test    # Run utils tests
```

Requires **Java 23** (auto-downloaded via Foojay toolchain plugin).

---

## ⚠️ Security Notes

- **Never commit credentials** to version control
- Share server details only via encrypted messaging (Signal, Telegram, WhatsApp)
- Rotate your password by deleting `~/.shadowsocks-vpn/server.conf` and re-running setup
- Your public IP may change — check with `curl ifconfig.me`

---

## 🆘 Troubleshooting

| Problem | Solution |
|---------|----------|
| Can't connect | Check port forwarding (TCP + UDP) |
| Connection drops | Ensure server machine isn't sleeping |
| Server not running | Run `bash vpn-setup/setup-vpn.sh` |
| Slow speed | Normal — traffic routes through your server |
| `ss-server` not found | Install via your package manager (see Prerequisites) |
| Blocked by firewall | Open the port in your OS firewall and router |

---

## 📱 Android App

Shabtab (repository `RezaVPN`) connects to all three VPN3 protocols and to VPN1. Paste the contents of
`~/.sarv-server/client/subscription.txt` into it and tap Connect.

## License

MIT
