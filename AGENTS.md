# AGENTS.md

## Project Overview

Personal VPN server with three approaches for bypassing internet censorship:
- **VPN3** (`vpn3-setup/`): sing-box multi-protocol server — VLESS+REALITY (TCP 443 + alt port), Hysteria2, Shadowsocks 2022. **The recommended setup for Iran.** Runs on a home machine (residential IP is the point).
- **VPN1** (`vpn-setup/`): Shadowsocks (`ss-server` via `shadowsocks-libev`) — fast, works in most countries
- **VPN2** (`vpn2-setup/`): DNSTT DNS tunnel + SSH — bypasses DPI in Iran/China where Shadowsocks is blocked

Plus a Kotlin/Gradle scaffold (`app/` + `utils/`) for a future Android client. No Docker — everything runs natively.

## Architecture

- **`vpn-setup/`** — Bash scripts for Shadowsocks VPN server lifecycle (macOS/Linux/WSL2):
  - `setup-vpn.sh` — macOS/Linux: generates config, starts `ss-server`, prints `ss://` link
  - `setup-vpn-windows.sh` — WSL2: same + prints PowerShell firewall/portproxy commands
  - `start-vpn.sh` / `stop-vpn.sh` / `status-vpn.sh` — manage a running server
  - `test-native.sh` — E2E test: `ss-server` + `ss-local` + curl through SOCKS5
- **`vpn3-setup/`** — scripts for the sing-box multi-protocol server (Bash for macOS/Linux, PowerShell for Windows):
  - `lib.sh` / `render.sh` — sourced helpers: state paths, and the *only* place the server config, share links and client profile are generated
  - `setup-multi.sh` — generates secrets once, writes config, starts, writes the client bundle
  - `start-multi.sh` / `stop-multi.sh` / `status-multi.sh` — lifecycle; status prints no secrets
  - `links-multi.sh [host] [--show]` — rebuild client links (after an IP change)
  - `test-multi.sh` — loopback E2E through all four paths + checks LAN is unreachable through the proxy
  - `ddns-multi.sh setup|status|update|off` — DuckDNS: writes `ddns.env` (token, chmod 600) + generated `ddns-update.sh` into the state dir, schedules it every 5 min (launchd `com.sarv.ddns` / systemd `sarv-ddns.timer` / cron), sets `SERVER_HOST` to the name and rebuilds links. Windows: `sarv-server.ps1 ddns|ddns-off`, task `Sarv DuckDNS`. `DUCKDNS_URL` and `SARV_NO_SCHEDULE` env vars are test hooks only
  - `updates-multi.sh on|status|send|off` — link updates: writes `updates.env` + `updates-key.pem` (RSA, secret) + generated `updates-send.sh`, which leaves the signed, encrypted `links.txt` on public ntfy servers (on change, else every 3 h; checked every 5 min) and adds a `sarv://updates?...` line to the links. Windows: `sarv-server.ps1 updates|updates-off`, task `Sarv Link Updates`
  - `schedule.sh` — sourced helper: installs the 5-minute jobs (launchd / systemd / cron) for the two scripts above
  - `autostart-multi.sh on|off|status` — start at boot: launchd daemon `com.sarv.server` (macOS), systemd `sarv-server.service` with CAP_NET_BIND_SERVICE (Linux). start/stop/status delegate to it when installed
  - `windows/sarv-server.ps1` — native Windows port (PowerShell 5.1+, no WSL): setup/start/stop/status/links/test/uninstall; downloads checksum-pinned sing-box, firewall rules, SYSTEM scheduled task at boot. `windows/*.cmd` are double-click launchers that self-elevate. **Its config/link templates duplicate `render.sh`: change both together**
- **`SETUP_WINDOWS.md` / `SETUP_MACOS.md` / `SETUP_LINUX.md`** — standalone step-by-step operator guides for VPN3 (router, outside test, moving keys, troubleshooting). Quote script messages exactly; update them when script behaviour or wording changes
- **`vpn2-setup/`** — Bash scripts for DNSTT DNS tunnel server (Linux VPS only):
  - `setup-dnstt-server.sh` — wraps [bugfloyd/dnstt-deploy](https://github.com/bugfloyd/dnstt-deploy) with guided setup
  - `create-ssh-user.sh` — creates SSH users for DNSTT clients
  - `start-dnstt.sh` / `stop-dnstt.sh` / `status-dnstt.sh` — manage via systemd
- **`app/`** — Kotlin JVM module (placeholder `main()` using `utils`). Entry: `org.example.app.AppKt`
- **`utils/`** — Shared Kotlin utilities (`Printer` class using kotlinx-datetime, serialization, coroutines)
- **`buildSrc/`** — Gradle convention plugin (`kotlin-jvm.gradle.kts`): JVM toolchain Java 23, JUnit 5

## Key Conventions

- **Names**: the product is Shabtab (app) and Shabtab Home (server), formerly Sarv. Only what people read was renamed. Never rename the identifiers: `~/.sarv-server`, `C:\ProgramData\Sarv-Server`, `sarv-server.ps1`, service and task names, the `sarv://` scheme, the `SARV1`/`SARV-LINKS` message format, the `Sarv-1-...` link names (the app matches servers by them) and the app id `diana.soleil.design.sarv`.
- **`.cmd` files must use CRLF** (`.gitattributes` enforces it); keep `sarv-server.ps1` ASCII-only (Windows PowerShell 5.1 reads BOM-less files as ANSI) and write files from it with UTF-8 no BOM + LF.
- **Shell scripts must use LF line endings** — `.gitattributes` enforces `eol=lf` for `*.sh`. CRLF breaks bash in WSL2.
- **VPN1 state**: `~/.shadowsocks-vpn/` — `server.conf`, `ss-server.pid`, `ss-server.log`, `connection-info.txt`. Scripts are idempotent.
- **VPN3 state**: `~/.sarv-server/` (Windows: `C:\ProgramData\Sarv-Server\`, Administrators-only ACL; same `state.env` format, so state moves between OSes) — `state.env` (secrets, ports; chmod 600), `server.json` (regenerated from state on every start), `client/` (links, subscription, sing-box profile, QR codes). Edit `state.env`, never `server.json`.
- **VPN3 link formats** must stay in step with the Shabtab app's parser (`shared/.../ShareLink.kt` in the RezaVPN repo): `vless://…security=reality…`, `hysteria2://…pinPubSHA256=…`, SIP002 `ss://method:pct-encoded-password@…`.
- **Link update message format** (`SARV1.<key>.<body>.<signature>`) lives in three places that must change together: `updates-multi.sh`, `sarv-server.ps1`, and the app's `UpdateFeed.kt` / `FeedCrypto.kt`. The app's `FeedCryptoTest` opens a real message from each script; regenerate its fixtures with throwaway keys and a fake IP.
- **VPN3 must keep the `ip_is_private → reject` route rule**: without it anyone holding a link can reach the home LAN.
- **VPN2 state**: `~/.dnstt-vpn/` (local) + `/etc/dnstt/` (system). Managed by systemd service `dnstt-server`.
- **No credentials in repo** — generated at runtime. `README.private.md` is gitignored.
- **VPN1 cipher**: always `chacha20-ietf-poly1305` (hardcoded in all `vpn-setup/` scripts).
- **VPN2 tunnel mode**: SSH (not SOCKS). Client app: NetMod VPN (Android) with DNSTT+SSH.

## Build & Run

```bash
./gradlew build          # Build Kotlin modules
./gradlew :app:run       # Run JVM app
./gradlew :utils:test    # Run tests (JUnit 5)
```

Requires Java 23 (auto-provisioned via Foojay toolchain plugin in `settings.gradle.kts`).

## VPN Server Commands

```bash
# VPN1 — Shadowsocks (macOS/Linux/WSL2)
bash vpn-setup/setup-vpn.sh               # macOS/Linux: full setup + start
bash vpn-setup/setup-vpn-windows.sh       # WSL2: setup + firewall instructions
bash vpn-setup/start-vpn.sh              # Start (config must exist)
bash vpn-setup/stop-vpn.sh               # Stop
bash vpn-setup/status-vpn.sh             # Status + active connections

# VPN3 — multi-protocol sing-box (macOS/Linux; Windows: double-click vpn3-setup\windows\Setup Shabtab Home.cmd)
bash vpn3-setup/setup-multi.sh           # full setup + start (idempotent)
bash vpn3-setup/test-multi.sh            # E2E over loopback, all four paths
bash vpn3-setup/status-multi.sh          # status, no secrets
bash vpn3-setup/links-multi.sh           # rebuild client files after an IP change
bash vpn3-setup/autostart-multi.sh on    # start at boot (launchd / systemd)

# VPN2 — DNSTT (Linux VPS only, requires root)
sudo bash vpn2-setup/setup-dnstt-server.sh   # Install DNSTT + generate keys
sudo bash vpn2-setup/create-ssh-user.sh      # Create SSH user for clients
sudo bash vpn2-setup/start-dnstt.sh          # Start
sudo bash vpn2-setup/stop-dnstt.sh           # Stop
sudo bash vpn2-setup/status-dnstt.sh         # Status + config + public key
```

## Dependencies

- **VPN1 runtime**: `shadowsocks-libev` (`ss-server`), `curl`, `openssl`
- **VPN3 runtime**: `sing-box` ≥ 1.13 (Homebrew / SagerNet apt repo; installed by the setup script), `openssl`, `curl`; optional `qrencode`
- **VPN2 runtime**: `dnstt-server` (downloaded by deploy script), `iptables`, `sshd`, `curl` — Linux VPS with systemd
- **VPN2 external**: Domain name + Cloudflare DNS (A record + NS record)
- **Kotlin**: version catalog at `gradle/libs.versions.toml` — Kotlin 2.2.20, kotlinx-datetime, kotlinx-serialization-json, kotlinx-coroutines
- **Gradle**: convention plugin in `buildSrc/` applies to `app` and `utils`

## Important Patterns

- When adding/editing shell scripts, always ensure LF line endings (`.gitattributes` handles git, but verify with `file script.sh`)
- `setup-vpn*.sh` are source of truth for VPN1 config — changes to port/password/cipher must propagate to `start-vpn.sh` and `test-native.sh`
- `ss://` links use format `ss://BASE64(method:password)@host:port#name`
- VPN2 scripts are wrappers around `dnstt-deploy` — the upstream script handles binary download, key generation, iptables, and systemd service creation
- VPN2 requires domain DNS records set up *before* running server setup (A record → server IP, NS record → A record)
- Platform detection: WSL via `grep -qi microsoft /proc/version`, macOS via `uname == Darwin`
- All VPN2 scripts require root (`sudo`) — DNSTT binds to privileged port 53
