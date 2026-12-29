# Shabtab Home server on macOS: step by step

This guide sets up the multi-protocol VPN server (VLESS + REALITY, Hysteria2, Shadowsocks 2022) on a
Mac at home, so your brother in Iran can connect through it. Follow the steps in order. You type a few
commands into Terminal; each one is shown in full.

Other systems: [SETUP_WINDOWS.md](SETUP_WINDOWS.md), [SETUP_LINUX.md](SETUP_LINUX.md).
Background on why the server works this way: [MULTI_SETUP.md](MULTI_SETUP.md).

---

## What you need

- A Mac (Apple silicon or Intel, macOS 13 or newer) that can **stay on and plugged in**. A Mac mini or
  iMac is ideal; a MacBook works if the **lid stays open**.
- Your Mac login password (an Administrator account).
- The **router's admin page** login (often printed on a sticker on the router).
- Your phone with the **Shabtab** app, to test from outside before anything goes to Iran.
- About 30 minutes.

**How to open Terminal:** press **Cmd + Space**, type `Terminal`, press Enter. To run a command,
paste it and press Enter. When Terminal asks for a password, typing shows nothing; type it and press
Enter.

---

## Step 1: Decide: new server or moving the old one?

- **Moving the server from another computer:** your brother already has links. If you bring the old
  keys along, **his links keep working and you send nothing new**. Do Step 4.
- **Brand-new server:** skip Step 4. You will send him new links at the end.

## Step 2: Install Homebrew (once)

Homebrew installs the server program (sing-box). Check whether you have it:

```bash
brew --version
```

If that prints "command not found", install it with the command from **https://brew.sh**:

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

At the end it prints **"Next steps"** with two or three commands to add Homebrew to your PATH. Run
those, then close Terminal and open it again. Optional, for QR codes of the links:

```bash
brew install qrencode
```

## Step 3: Download the scripts

```bash
cd ~
git clone https://github.com/hossein6464/VPN.git
cd ~/VPN
```

If macOS offers to install "command line developer tools" for `git`, click **Install**, wait, and run
the `git clone` line again.

The repository holds only scripts. Your keys are never in it. Every command below is run from
`~/VPN`; if you open a new Terminal window, run `cd ~/VPN` first.

## Step 4 (only when moving): bring the old keys

Copy these files from the old computer onto a **USB stick**. Do not email them or send them
through a chat app: they are the keys to your connection.

- `state.env`
- `h2-cert.pem`
- `h2-key.pem`
- `updates.env` and `updates-key.pem`, if they are there (link updates)

They are in:

- **Windows:** `C:\ProgramData\Sarv-Server\` (type it into File Explorer's address bar; click
  **Continue** if asked for permission).
- **Another Mac or Linux:** `~/.sarv-server/`.

On this Mac, with the USB stick plugged in (replace `USBNAME` with the stick's name in Finder):

```bash
mkdir -p ~/.sarv-server
cp /Volumes/USBNAME/state.env /Volumes/USBNAME/h2-cert.pem /Volumes/USBNAME/h2-key.pem ~/.sarv-server/
cp /Volumes/USBNAME/updates* ~/.sarv-server/   # only if you have them
chmod 700 ~/.sarv-server && chmod 600 ~/.sarv-server/*
```

Then wipe the files from the USB stick.

**Stop the old server** before going on, so two computers do not answer with the same keys. On
Windows run `Uninstall Shabtab Home.cmd`; on a Mac or Linux run `bash vpn3-setup/autostart-multi.sh off`.

## Step 5: Run the setup

```bash
bash vpn3-setup/setup-multi.sh
```

It:

- installs sing-box with Homebrew, if needed;
- uses the keys from Step 4, or creates new ones in `~/.sarv-server/`;
- starts the server and writes the links for your brother.

Near the end it asks **"Start the server automatically when this computer boots? [Y/n]"**. Press
**Enter** (yes) and type your Mac password when asked. From then on, the server:

- starts when the Mac starts, **before anyone logs in**;
- restarts itself if it ever stops;
- keeps the Mac from sleeping while it is plugged in.

It ends with **MULTI-PROTOCOL SERVER IS READY** and a list like this:

```
Forward these ports on your router to this computer (192.168.1.23):
  TCP 443      VLESS + REALITY (main, the strongest path)
  TCP 27994    VLESS + REALITY (alternate port)
  UDP 24833    Hysteria2 (fast when the carrier lets UDP through)
  TCP+UDP 28903  Shadowsocks 2022
```

**Write down the four ports and the address in brackets.** Your numbers will differ from these. When
you moved the keys, they are the same as on the old computer.

If you see a ❌ line instead, see **Troubleshooting** below.

## Step 6: Allow it through the macOS firewall

Open **System Settings → Network → Firewall**.

- If the firewall is **off**, there is nothing to do.
- If it is **on**, click **Options…**, click **+**, press **Cmd + Shift + G**, type
  `/opt/homebrew/bin/sing-box` (Intel Macs: `/usr/local/bin/sing-box`), click **Open**, and make sure
  it says **Allow incoming connections**. Also make sure **Block all incoming connections** is off.

## Step 7: Test it on the Mac

```bash
bash vpn3-setup/test-multi.sh
```

You should see:

```
✅ reality-main
✅ reality-alt
✅ hysteria2
✅ ss2022
✅ home network (192.168.1.1) is not reachable through the VPN
```

The last line confirms that someone using the VPN cannot reach your router or other devices at home.

## Step 8: Keep the Mac awake and powered

The server keeps the Mac awake while it is plugged in, but check these once in **System Settings**:

- **Battery** (MacBook) → **Options…** → turn on **Prevent automatic sleeping on power adapter when
  the display is off**.
- **Energy** (desktop Macs) → turn on **Prevent automatic sleeping when the display is off** and
  **Start up automatically after a power failure**.
- MacBook: **do not close the lid**. A closed lid sleeps the Mac no matter what.

## Step 9: Give the Mac a fixed address on your network

The router has to know which device to send VPN traffic to. Most routers hand out addresses that can
change after a restart, which would silently break the forwarding in Step 10.

1. Open the router's admin page. It is usually **http://192.168.1.1**, **http://192.168.0.1** or
   **http://10.0.0.1** (the first three parts match the Mac's address from Step 5).
2. Find **DHCP reservation**, **Static lease**, **Address reservation** or **Reserved IP** (often
   under LAN, Network or Advanced).
3. Reserve the Mac's current address for this Mac. It is listed by its name or its MAC address.

Prefer an Ethernet cable over Wi-Fi if the router is nearby: it is faster and steadier.

## Step 10: Forward the four ports on the router

In the router's admin page, find **Port forwarding** (also called **Virtual servers**, **NAT**, or
**Gaming**). Add one rule per line below, using **your** ports from Step 5 and the Mac's address:

| Name | Protocol | External port | Internal port | Device / internal IP |
|---|---|---|---|---|
| Sarv-1 | TCP | (main port, usually 443) | same | the Mac |
| Sarv-2 | TCP | (alternate REALITY port) | same | the Mac |
| Sarv-3 | UDP | (Hysteria2 port) | same | the Mac |
| Sarv-4 | TCP **and** UDP (or "Both") | (Shadowsocks port) | same | the Mac |

Save or apply. Some routers need a restart.

**If port 443 is refused** ("port in use" or "reserved"), the router uses it for its own remote admin.
Turn off remote management in the router, or see "Your router or ISP will not give you port 443"
under Troubleshooting.

## Step 11: Test from outside your home (the real test)

This is the test that matters. Do it before sending anything to Iran.

1. Copy the links to the clipboard:

   ```bash
   bash vpn3-setup/links-multi.sh
   pbcopy < ~/.sarv-server/client/links.txt
   ```

2. Paste them into Signal's **Note to Self** or a WhatsApp chat with yourself.
3. On the phone, copy that message, open **Shabtab** and tap **Paste links**. Four servers appear,
   plus **Automatic**. Pasting again later replaces them rather than adding copies.
4. **Turn Wi-Fi off** so the phone uses mobile data.
5. Select **Automatic** and tap **Connect**.
6. Open **https://ipinfo.io** in the phone's browser. It should show **your home internet provider
   in Canada**, not your mobile carrier.
7. Also try each server on its own: Disconnect, select one, Connect, load a page. Do all four.

If one path fails only here (but passed Step 7), its port forward in Step 10 is the likely cause. If
nothing works, see "Works at home but not from outside" under Troubleshooting.

## Step 12: Check it survives a restart

1. Restart the Mac. **Do not log in.** Wait two minutes.
2. On the phone (mobile data), connect again. It should work, because the server starts before anyone
   logs in.
3. Log in and run `bash vpn3-setup/status-multi.sh`. It should say **RUNNING** and
   **Start at boot: on**.

## Step 13: Set up DuckDNS (recommended)

Your home's public IP address changes from time to time (after a router restart, or when your ISP
feels like it). Every time it does, the links stop working until you send new ones, which is hard to
do while Iran's internet is disrupted. A free **DuckDNS name** fixes that: the links use a name like
`myhome.duckdns.org`, and this computer keeps the name pointing at your home every 5 minutes.

1. Go to **https://www.duckdns.org** and sign in (with Google, GitHub or another account it offers).
2. Under **domains**, type a name and click **add domain**. Pick something that says nothing about you
   or your brother (not your name, not "vpn"). Only lowercase letters, numbers and `-`.
3. At the top of the page, next to **token**, copy the token (it looks like `a1b2c3d4-...`). Keep it
   private: it controls the name.
4. Run:

   ```bash
   bash vpn3-setup/ddns-multi.sh setup
   ```

   It asks for your password once, to install the updater.
5. Type the name (just the part before `.duckdns.org`) and press Enter, then paste the token and press
   Enter. The token stays hidden while you type or paste.
6. You should see:

   ```
   myhome.duckdns.org now points at 203.0.113.45
   It is updated every 5 minutes and at boot.
   The links now use myhome.duckdns.org instead of the IP address.
   ```

The links have changed this once, so send the new ones in the next step (`bash vpn3-setup/links-multi.sh --show`). From then on
they keep working when your IP changes.

**Moving from another computer that already used DuckDNS?** Turn it off on the old one first
(on a Mac or Linux: `bash vpn3-setup/ddns-multi.sh off`; on Windows: run `sarv-server.ps1 ddns-off` in an Administrator PowerShell (see the Windows guide)), then do this step on the new one with the same name and token. Your brother's links stay
the same if the name is the same.

**One caveat:** if Iran ever blocks or tampers with DuckDNS names, name-based links stop resolving
while the raw IP still works. Keep a backup: see "If the DuckDNS name stops working in Iran" under
Troubleshooting.

## Step 14: Turn on link updates (recommended)

DuckDNS covers a new IP address. It does not cover a blocked port, new keys or a blocked DuckDNS name.
With link updates on, this computer leaves its current links, **encrypted and signed**, on four public
message servers (ntfy). When Shabtab cannot connect, it looks there, takes the new links and tries
again by itself.

1. Run:

   ```bash
   bash vpn3-setup/updates-multi.sh on
   ```

2. Each of the four places should say `ok`. One that fails is not a problem; it is tried again later.
3. Send the links as in Step 15. There is now a **fifth line that starts with `sarv://`**. It tells the
   app where to look, so send all the lines.

**He needs Shabtab 1.2.0 or newer.** Older versions ignore the fifth line, so after he updates the app
he has to paste the links once more.

Good to know:

- The message servers see an encrypted message and this computer's address, nothing else. Nobody else
  can put links in the app: it accepts only what was signed with the key on this computer.
- They keep a message for about 12 hours. If this computer is off longer than that, there is nothing to
  find until it is back on.
- They may be blocked in Iran too. That is why there are four, and why the app also checks while it is
  connected.
- **Only one computer should do this.** If you move the server, turn it off on the old one (`bash vpn3-setup/updates-multi.sh off`),
  bring `updates.env` and `updates-key.pem` along (Step 4), and do this step on the new one.

## Step 15: Send the links to your brother

- **If you moved the keys in Step 4** and did not just switch to DuckDNS in Step 13, he needs
  nothing new, provided your home's public address is the same. `status-multi.sh` warns you if it is not.
- **Otherwise**, send him the links (Step 11 puts them on the clipboard) over **Signal or WhatsApp,
  never SMS or email**. In Shabtab he taps **Paste links**, then **Automatic**, then **Connect**. On
  an iPhone he can paste them into Streisand, V2Box or Hiddify. The Persian guide for him is
  [CLIENT_GUIDE.fa.md](CLIENT_GUIDE.fa.md).

Then delete the links from your own chats.

Ask him to turn on Android's kill switch once, so nothing goes out unprotected while the VPN
reconnects: Settings → Network & internet → VPN → ⚙️ next to Shabtab → turn on **Always-on VPN**
and **Block connections without VPN**. The Persian guide has the steps, including Samsung's menu
names. With it on, apps he set to bypass the VPN (bank apps) get no internet until he turns
**Block connections without VPN** off again.

---

## Day to day

Run these from `~/VPN` in Terminal.

```bash
bash vpn3-setup/status-multi.sh          # running? address changed? DuckDNS updating? who is connected?
bash vpn3-setup/ddns-multi.sh status     # DuckDNS name and its last update
bash vpn3-setup/updates-multi.sh status  # link updates: which places have the current links
bash vpn3-setup/test-multi.sh            # checks all four paths on this Mac
bash vpn3-setup/links-multi.sh --show    # rebuild the links with the current address and print them
bash vpn3-setup/stop-multi.sh            # stop (comes back at the next boot)
bash vpn3-setup/start-multi.sh           # start again
bash vpn3-setup/setup-multi.sh           # safe to run again; keeps the same keys and links
```

`start` and `stop` ask for your password while start-at-boot is on.

To get the latest scripts later: `cd ~/VPN && git pull`, then run `setup-multi.sh` again.

## Changing settings

**DuckDNS name:** see Step 13. To stop using it (the links go back to the raw IP, so resend them):

```bash
bash vpn3-setup/ddns-multi.sh off
```

**Change the website REALITY imitates** (if REALITY alone stops working in Iran; pick a big site that
opens in Iran without a VPN and supports TLS 1.3):

```bash
REALITY_SNI=www.example.com bash vpn3-setup/setup-multi.sh
```

After changing the website, resend the links.

**Change a port:** `open -e ~/.sarv-server/state.env`, change `REALITY_PORT=` (or another `_PORT=`
line), save, then run `bash vpn3-setup/stop-multi.sh && bash vpn3-setup/start-multi.sh && bash vpn3-setup/links-multi.sh`.
Update the router (Step 10) and resend the links.

**Turn start-at-boot on or off:**

```bash
bash vpn3-setup/autostart-multi.sh on
bash vpn3-setup/autostart-multi.sh off
```

## Where things are

| What | Where |
|---|---|
| Keys and settings | `~/.sarv-server/state.env` (and `h2-cert.pem`, `h2-key.pem`) |
| Links, subscription, client profile, QR codes | `~/.sarv-server/client/` (`open ~/.sarv-server/client`) |
| Server log | `~/.sarv-server/sing-box.log` |
| DuckDNS settings and last result | `~/.sarv-server/ddns.env`, `~/.sarv-server/ddns.last` |
| Link updates: settings, signing key, last result | `~/.sarv-server/updates.env`, `updates-key.pem`, `updates.last` |
| Start-at-boot service | `/Library/LaunchDaemons/com.sarv.server.plist` |

---

## Troubleshooting

**"brew: command not found" after installing Homebrew.** Run the "Next steps" commands Homebrew
printed, then open a new Terminal window.

**"www.speedtest.net did not complete a TLS 1.3 handshake from here."** The Mac could not reach that
site. Check the internet connection, or pick another site with `REALITY_SNI=` (see "Changing settings").

**"TCP 443 is already in use on this computer; using 8443."** Another program holds port 443. The
server works on 8443, but 443 disguises better. Find the program with
`sudo lsof -nP -iTCP:443 -sTCP:LISTEN`, quit it, change `REALITY_PORT=8443` back to `443` (see
"Change a port").

**"Server failed to start."** The setup prints the last log lines. Usually a port is taken by another
program. Read the whole log with `tail -50 ~/.sarv-server/sing-box.log`.

**Status says "The public address changed since the links were made."** Your home internet address
changed. Run `bash vpn3-setup/links-multi.sh` and send the new links. Setting up DuckDNS (Step
13) stops this from happening.

**"DuckDNS refused the update."** The name is not in your DuckDNS account, or the token is wrong. Check
both at https://www.duckdns.org (copy the token again; type only the part before `.duckdns.org`).

**Status shows "Dynamic DNS" with an old last update, or an error.** This computer could not reach
DuckDNS (check the internet), or the token was regenerated on the DuckDNS site. Run
`bash vpn3-setup/ddns-multi.sh setup` again with the current token.

**If the DuckDNS name stops working in Iran** (all four paths fail for your brother while your phone
test on mobile data still works), Iran may be tampering with the name. Send him links that use the raw
IP as a backup: `bash vpn3-setup/links-multi.sh <your public IP> --show` (the IP is in
`status-multi.sh`'s "last update" line). They have the same server names, so pasting them replaces the name-based
ones on his phone. Afterwards run `bash vpn3-setup/links-multi.sh` to put the name-based files back.

**Your brother cannot connect, or it is slow.** Ask him to open **Settings → Test and report** in Shabtab
(1.2.0 or newer) and send you the result. It has no addresses or keys in it. How to read it:

| The report says | Likely reason |
|---|---|
| `port does not answer` on every path | The server is off, the port rules are wrong, or the address is blocked. Test from your own phone on mobile data to tell which |
| `port answers but nothing gets through` | That path is being filtered. Others may still work |
| `STALLS` | That path is being throttled |
| `no reply over UDP` | UDP is blocked on that network; common, and the other paths cover it |
| `Server name lookup: FAILED` or `DIFFERENT` | The DuckDNS name is blocked or tampered with |
| `Internet without VPN: no answer` | Google is not reachable from there at all, perhaps a shutdown |

**Link updates say a place "did not accept the last message".** It is tried again every 30 minutes. One
working place is enough. If none works, check the internet connection, then turn link updates on again.

**Works at home but not from outside.**
1. Check each rule in Step 10: right ports, right protocol (TCP vs UDP), right Mac address.
2. Check the Mac's address has not changed (Step 9); `status-multi.sh` shows the current one.
3. Check the macOS firewall (Step 6).
4. **Check for CGNAT.** Compare the "WAN" or "Internet" address on the router's status page with the
   "Public address" in `status-multi.sh`. If they differ, or the router's starts with `100.64` to
   `100.127`, your ISP shares one address between many homes and nobody can reach you from outside.
   Call the ISP and ask for a **public IPv4 address** (often free, sometimes a small fee).
5. Some ISPs block incoming connections on port 443. The alternate REALITY port still works if so.

**Your router or ISP will not give you port 443.** Use the alternate port only, or change
`REALITY_PORT` to another port, for example `8443` (see "Change a port").

**Only Hysteria2 fails from outside.** Many mobile carriers, and many in Iran, drop UDP. That is
expected; the other three paths cover it.

**Everything stopped working from Iran at once, but your phone test still works.** The address may be
blocked inside Iran, or Iran may be in an internet shutdown. Blocks on an address have lifted after a
day to a week. Restarting your modem may give you a new address; then resend the links.

**It stopped after the Mac slept.** Check Step 8, and keep a MacBook's lid open.

## Revoking the links (starting over)

If the links leak to someone you do not trust, make new keys. Everyone, including your brother, needs
the new links afterwards.

```bash
bash vpn3-setup/stop-multi.sh
bash vpn3-setup/updates-multi.sh off
rm -f ~/.sarv-server/state.env ~/.sarv-server/updates.env ~/.sarv-server/updates-key.pem
bash vpn3-setup/setup-multi.sh
bash vpn3-setup/updates-multi.sh on      # if you use link updates
```

Ports and keys are new: update the router (Step 10).
Send the new links **by hand**. Link updates cannot do it this time: whoever has the old links could
read them there too.

## Removing it completely

```bash
bash vpn3-setup/updates-multi.sh off
bash vpn3-setup/ddns-multi.sh off
bash vpn3-setup/autostart-multi.sh off
bash vpn3-setup/stop-multi.sh
rm -rf ~/.sarv-server
brew uninstall sing-box qrencode
```

Then delete the folder you downloaded the scripts into (`~/VPN` if you followed Step 3), remove the four port-forwarding rules on the router, and the firewall entry from Step 6.
