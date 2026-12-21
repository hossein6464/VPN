# Sarv server on macOS: step by step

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
- Your phone with the **Sarv VPN** app, to test from outside before anything goes to Iran.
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

Copy these three files from the old computer onto a **USB stick**. Do not email them or send them
through a chat app: they are the keys to your connection.

- `state.env`
- `h2-cert.pem`
- `h2-key.pem`

They are in:

- **Windows:** `C:\ProgramData\Sarv-Server\` (type it into File Explorer's address bar; click
  **Continue** if asked for permission).
- **Another Mac or Linux:** `~/.sarv-server/`.

On this Mac, with the USB stick plugged in (replace `USBNAME` with the stick's name in Finder):

```bash
mkdir -p ~/.sarv-server
cp /Volumes/USBNAME/state.env /Volumes/USBNAME/h2-cert.pem /Volumes/USBNAME/h2-key.pem ~/.sarv-server/
chmod 700 ~/.sarv-server && chmod 600 ~/.sarv-server/*
```

Then wipe the files from the USB stick.

**Stop the old server** before going on, so two computers do not answer with the same keys. On
Windows run `Uninstall Sarv Server.cmd`; on a Mac or Linux run `bash vpn3-setup/autostart-multi.sh off`.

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
3. On the phone, copy that message, open **Sarv VPN** and tap **Paste links**. Four servers appear,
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

## Step 13: Send the links to your brother

- **If you moved the keys in Step 4**, he needs nothing new, provided your home's public address is the
  same. `status-multi.sh` warns you if it is not.
- **Otherwise**, send him the links (Step 11 puts them on the clipboard) over **Signal or WhatsApp,
  never SMS or email**. In Sarv VPN he taps **Paste links**, then **Automatic**, then **Connect**. On
  an iPhone he can paste them into Streisand, V2Box or Hiddify. The Persian guide for him is
  [CLIENT_GUIDE.fa.md](CLIENT_GUIDE.fa.md).

Then delete the links from your own chats.

---

## Day to day

Run these from `~/VPN` in Terminal.

```bash
bash vpn3-setup/status-multi.sh          # running? address changed? who is connected?
bash vpn3-setup/test-multi.sh            # checks all four paths on this Mac
bash vpn3-setup/links-multi.sh --show    # rebuild the links with the current address and print them
bash vpn3-setup/stop-multi.sh            # stop (comes back at the next boot)
bash vpn3-setup/start-multi.sh           # start again
bash vpn3-setup/setup-multi.sh           # safe to run again; keeps the same keys and links
```

`start` and `stop` ask for your password while start-at-boot is on.

To get the latest scripts later: `cd ~/VPN && git pull`, then run `setup-multi.sh` again.

## Changing settings

**Use a name instead of the raw IP** (so links survive IP changes; get a free name at
https://www.duckdns.org and set up its updater on this Mac):

```bash
SERVER_HOST=yourname.duckdns.org bash vpn3-setup/setup-multi.sh
```

**Change the website REALITY imitates** (if REALITY alone stops working in Iran; pick a big site that
opens in Iran without a VPN and supports TLS 1.3):

```bash
REALITY_SNI=www.example.com bash vpn3-setup/setup-multi.sh
```

After either one, resend the links.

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
changed. Run `bash vpn3-setup/links-multi.sh` and send the new links. A DuckDNS name (see "Changing
settings") stops this from happening.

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
rm ~/.sarv-server/state.env
bash vpn3-setup/setup-multi.sh
```

Ports and keys are new: update the router (Step 10) and send the new links.

## Removing it completely

```bash
bash vpn3-setup/autostart-multi.sh off
bash vpn3-setup/stop-multi.sh
rm -rf ~/.sarv-server
brew uninstall sing-box qrencode
```

Then delete the folder you downloaded the scripts into (`~/VPN` if you followed Step 3), remove the four port-forwarding rules on the router, and the firewall entry from Step 6.
