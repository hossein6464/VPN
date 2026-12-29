# VPN3: multi-protocol server (recommended for Iran)

One server, four independent ways in. If the filter blocks one, the client moves to the next
without the person in Iran doing anything.

| # | Path | Port | Why it is there |
|---|------|------|-----------------|
| 1 | VLESS + REALITY | TCP 443 | Looks like a normal TLS 1.3 visit to a real website. The path with the best track record in Iran. |
| 2 | VLESS + REALITY | TCP, random high port | Same protocol; survives interference aimed at port 443. |
| 3 | Hysteria2 (obfuscated) | UDP, random high port | Fast on bad lines. Many Iranian carriers drop UDP, some do not. |
| 4 | Shadowsocks 2022 | TCP+UDP, random high port | Last resort, and the only one older Shadowsocks-only clients understand. |

The engine is [sing-box](https://sing-box.sagernet.org). State lives in `~/.sarv-server/`, never in this repo.

## Why these choices (state of the filter, late 2026)

- Plain Shadowsocks and WireGuard are identified and dropped quickly. They are not disguised as anything.
- Datacenter addresses (Hetzner, OVH and others) are throttled after about ten packets and blocked in
  batches. **A home connection in Canada is not on those lists, which is the main advantage of this setup.**
- Cloudflare-fronted tunnels were throttled on every ISP through November 2026, so no CDN path is included.
- TLS fingerprints imitating Chrome were not blocked on any ISP tested; the links use `fp=chrome`.
- Nothing works during a full shutdown, when Iran disconnects from the outside internet altogether.

Sources: [MahsaNet monthly report, November 2026](https://github.com/net4people/bbs/issues/692),
[net4people thread on DPI changes](https://github.com/net4people/bbs/issues/628). Most of what is
written about this elsewhere comes from VPN sellers; treat it accordingly.

## Setup

**Step-by-step guides, written to follow on your own:** [Windows](SETUP_WINDOWS.md) ·
[macOS](SETUP_MACOS.md) · [Linux](SETUP_LINUX.md). They cover the router, testing from outside,
moving the server and troubleshooting. The summary below is the short version.

The same server runs on Windows, macOS and Linux. The secrets live in one folder, so you can move the
server to another computer and the links your brother has keep working (see "Moving the server").

### Windows 10 or 11 (native, no WSL)

1. Get this repository onto the PC: on GitHub, **Code → Download ZIP**, then right-click the zip →
   **Extract All**. (Or `git clone` it.)
2. Open the extracted folder, then `vpn3-setup\windows\`.
3. Double-click **`Setup Shabtab Home.cmd`** and click **Yes** when Windows asks for permission.
   If SmartScreen says "Windows protected your PC", click **More info → Run anyway**.

That one file does everything: downloads the official sing-box for Windows (checksum-verified), makes
the secrets, opens Windows Firewall for exactly these ports, registers a hidden background task that
starts **when Windows starts, before anyone signs in**, restarts the server within 5 minutes if it ever
stops, and offers to stop the PC sleeping while plugged in. State is kept in
`C:\ProgramData\Sarv-Server\`, readable by Administrators only.

The other files in that folder:

| Double-click | What it does |
|---|---|
| `Shabtab Home Status.cmd` | Running? Address changed? Who is connected? |
| `Test Shabtab Home.cmd` | Checks all four paths on this PC |
| `Show Shabtab Links.cmd` | Rebuilds the links (after your IP changed) and prints them |
| `Shabtab Home Start.cmd` / `Shabtab Home Stop.cmd` | Stop lasts until the next restart or 5 minutes |
| `Uninstall Shabtab Home.cmd` | Removes the task and firewall rules; keeps the secrets |

From PowerShell (as Administrator) the same script takes options:

```powershell
powershell -ExecutionPolicy Bypass -File vpn3-setup\windows\sarv-server.ps1 ddns
powershell -ExecutionPolicy Bypass -File vpn3-setup\windows\sarv-server.ps1 setup -RealitySni www.example.com
powershell -ExecutionPolicy Bypass -File vpn3-setup\windows\sarv-server.ps1 setup -ImportFrom D:\sarv-server
```

WSL is no longer needed. It still works, but on Windows 10 it cannot forward UDP, so Hysteria2 would
not reach it.

### macOS or Linux

```bash
bash vpn3-setup/setup-multi.sh
```

At the end it asks whether to **start the server at boot**; say yes on the machine that will host it.
You can change that later:

```bash
bash vpn3-setup/autostart-multi.sh on     # macOS: launchd daemon; Linux: systemd service
bash vpn3-setup/autostart-multi.sh off
```

On Linux the server binds port 443 without running as root (sing-box gets only that one permission).

### Then, once, on any system

1. **Forward the four ports** the setup prints from your router to this computer.
2. **Test from outside your home network** (phone on mobile data, Wi-Fi off) before sending anything to Iran.
3. **Send the client files** in the `client` folder over Signal or WhatsApp, never SMS or email:
   `subscription.txt` (one block to paste) or `links.txt`.

### Moving the server to another computer

Copy the state folder (`~/.sarv-server` on macOS/Linux, `C:\ProgramData\Sarv-Server` on Windows) to the
new computer over a USB stick, not email or chat. Only `state.env`, `h2-cert.pem` and
`h2-key.pem` matter, plus `updates.env` and `updates-key.pem` if link updates are on.

- To Windows: put it at `C:\Users\<you>\.sarv-server` and run `Setup Shabtab Home.cmd`; it imports it.
- To macOS/Linux: put it at `~/.sarv-server` and run `setup-multi.sh`.

Then stop the old one, and point the router's port forwards at the new computer. If it is in the same
house the public address is the same, so nothing needs resending. If you use link updates, turn them off
on the old computer and on again on the new one.

### Link updates: new links reach the app by themselves

`bash vpn3-setup/updates-multi.sh on` (Windows: `Turn On Link Updates.cmd`) leaves the current links,
encrypted and signed, on four public ntfy servers every 3 hours and within 5 minutes of a change. It
adds a `sarv://` line to the links, which Shabtab 1.2.0 or newer uses to find them when a connection
fails and every few hours while connected. Send the links once more after turning it on. Other apps
ignore the line.

If the links leak, updates must be replaced by hand too: the leaked `sarv://` line can read them. It
cannot be used to give the app false links.

## Day to day (macOS / Linux)

```bash
bash vpn3-setup/status-multi.sh    # running? address changed? who is connected?
bash vpn3-setup/start-multi.sh     # start (also keeps a Mac awake while it runs)
bash vpn3-setup/stop-multi.sh
bash vpn3-setup/test-multi.sh      # checks all four paths on this computer
bash vpn3-setup/links-multi.sh     # rebuild the client files, e.g. after your IP changed
```

## Things that will go wrong, and what to do

**Your home IP changes.** `status-multi.sh` warns when it has. Run `links-multi.sh` and send the new
block; pasting it into Shabtab replaces the old servers. To stop this happening, set up a free DuckDNS
name once: `bash vpn3-setup/ddns-multi.sh setup` (Windows: `Set Up DuckDNS.cmd`). It keeps the name
pointing at your home every 5 minutes and switches the links to the name. The name itself can be
blocked by DNS tampering, so keep the raw IP as a fallback (`links-multi.sh <ip>`).

**The computer sleeps or reboots.** With start-at-boot on (always on Windows; `autostart-multi.sh on`
elsewhere) the server comes back by itself after a reboot, including Windows Update restarts. A sleeping
computer carries nothing: keep it plugged in, and do not close a laptop lid.

**Everything stops working at once from Iran.** Either the address was blocked or a shutdown is in
progress. Blocks on an address have been reported to lift after a day to a week. Restarting the modem
often gets a new address from a home ISP; then run `links-multi.sh`.

**Only REALITY stops working.** The camouflage website may have been blocked in Iran. Pick another large
site that is reachable there without a VPN and supports TLS 1.3:
`REALITY_SNI=www.example.com bash vpn3-setup/setup-multi.sh`, then resend the links.

**Your ISP blocks inbound port 443.** Edit `REALITY_PORT` in `state.env`, then on macOS/Linux run
`stop-multi.sh`, `start-multi.sh` and `links-multi.sh`; on Windows run `Setup Shabtab Home.cmd` again.

## Safety

- The server refuses to connect clients to private addresses, so nobody with the links can reach your
  router or other devices at home. `test-multi.sh` checks this.
- Websites your brother visits see your home IP address. What he does online appears to come from you.
- The links are the keys. Anyone holding them can use your connection. To revoke them, delete
  `~/.sarv-server/state.env` (and `updates.env`, `updates-key.pem`) and run setup again. The setup guides
  have the exact steps.

## If the home server is not enough

`vpn2-setup/` (DNSTT) tunnels through DNS queries. It is slow, needs a rented Linux server and a domain,
and is worth setting up only as a spare for periods when ordinary connections are cut. See `DNSTT_SETUP.md`.
