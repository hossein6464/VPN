# Sarv server on Linux: step by step

This guide sets up the multi-protocol VPN server (VLESS + REALITY, Hysteria2, Shadowsocks 2022) on a
Linux computer at home, so your brother in Iran can connect through it. Follow the steps in order.

It is written for **Ubuntu (22.04 or newer) and Debian (12 or newer)**, desktop or server. Other
distributions work too, but you install sing-box yourself (Step 3). On Windows, do not use WSL: follow
[SETUP_WINDOWS.md](SETUP_WINDOWS.md) instead.

Other systems: [SETUP_WINDOWS.md](SETUP_WINDOWS.md), [SETUP_MACOS.md](SETUP_MACOS.md).
Background on why the server works this way: [MULTI_SETUP.md](MULTI_SETUP.md).

---

## What you need

- A 64-bit Linux computer that can **stay on and plugged in**, with **systemd** (Ubuntu and Debian
  have it) so the server can start at boot.
- A user account that can use **sudo**. Do not run the scripts as root; they ask for sudo when needed.
- The **router's admin page** login (often printed on a sticker on the router).
- Your phone with the **Sarv VPN** app, to test from outside before anything goes to Iran.
- About 30 minutes.

All commands go into a terminal (Ubuntu desktop: **Ctrl + Alt + T**), or an SSH session if the
machine has no screen. When sudo asks for a password, typing shows nothing; type it and press Enter.

---

## Step 1: Decide: new server or moving the old one?

- **Moving the server from another computer:** your brother already has links. If you bring the old
  keys along, **his links keep working and you send nothing new**. Do Step 5.
- **Brand-new server:** skip Step 5. You will send him new links at the end.

## Step 2: Install the basics

```bash
sudo apt update
sudo apt install -y git curl openssl qrencode libcap2-bin
```

## Step 3: Download the scripts

```bash
cd ~
git clone https://github.com/hossein6464/VPN.git
cd ~/VPN
```

The repository holds only scripts. Your keys are never in it. Every command below is run from
`~/VPN`; in a new terminal, run `cd ~/VPN` first.

**Not on Ubuntu or Debian?** Install sing-box 1.13 or newer from your distribution
(https://sing-box.sagernet.org/installation/package-manager/), then check `sing-box version`. On
Ubuntu and Debian the setup installs it for you from the official SagerNet repository.

## Step 4: Fix the computer's address on your network

The router has to know which device to send VPN traffic to. Most routers hand out addresses that can
change after a restart, which would silently break the port forwarding later.

1. Find this computer's address: `hostname -I` (the first one, e.g. `192.168.1.23`).
2. Open the router's admin page. It is usually **http://192.168.1.1**, **http://192.168.0.1** or
   **http://10.0.0.1** (the first three parts match the address above).
3. Find **DHCP reservation**, **Static lease**, **Address reservation** or **Reserved IP** (often
   under LAN, Network or Advanced) and reserve that address for this computer.

Prefer an Ethernet cable over Wi-Fi if the router is nearby.

## Step 5 (only when moving): bring the old keys

Copy these three files from the old computer onto a **USB stick** (or with `scp` over your home
network). Do not email them or send them through a chat app: they are the keys to your connection.

- `state.env`
- `h2-cert.pem`
- `h2-key.pem`

They are in:

- **Windows:** `C:\ProgramData\Sarv-Server\` (type it into File Explorer's address bar; click
  **Continue** if asked for permission).
- **A Mac or another Linux:** `~/.sarv-server/`.

On this computer (replace the USB path with yours; `ls /media/$USER` shows it):

```bash
mkdir -p ~/.sarv-server
cp /media/$USER/USBNAME/{state.env,h2-cert.pem,h2-key.pem} ~/.sarv-server/
chmod 700 ~/.sarv-server && chmod 600 ~/.sarv-server/*
```

Then wipe the files from the USB stick.

**Stop the old server** before going on, so two computers do not answer with the same keys. On
Windows run `Uninstall Sarv Server.cmd`; on a Mac or Linux run `bash vpn3-setup/autostart-multi.sh off`.

## Step 6: Run the setup

```bash
bash vpn3-setup/setup-multi.sh
```

It:

- installs sing-box from the official SagerNet package repository, if needed (asks for your password);
- uses the keys from Step 5, or creates new ones in `~/.sarv-server/`;
- gives sing-box permission to use port 443 without running as root (it may print
  **"Port 443 needs permission on Linux"** and ask for your password);
- starts the server and writes the links for your brother.

Near the end it asks **"Start the server automatically when this computer boots? [Y/n]"**. Press
**Enter** (yes). It installs a systemd service, `sarv-server`, that starts at boot, before anyone logs
in, and restarts the server if it ever stops.

It ends with **MULTI-PROTOCOL SERVER IS READY** and a list like this:

```
Forward these ports on your router to this computer (192.168.1.23):
  TCP 443      VLESS + REALITY (main, the strongest path)
  TCP 27994    VLESS + REALITY (alternate port)
  UDP 24833    Hysteria2 (fast when the carrier lets UDP through)
  TCP+UDP 28903  Shadowsocks 2022
```

**Write down the four ports.** Your numbers will differ from these. When you moved the keys, they are
the same as on the old computer.

If you see a ❌ line instead, see **Troubleshooting** below.

## Step 7: Open the firewall (if it is on)

Check:

```bash
sudo ufw status
```

- **"Status: inactive"** or "command not found": nothing to do.
- **"Status: active"**: allow the four ports, using **your** numbers from Step 6:

  ```bash
  sudo ufw allow 443/tcp
  sudo ufw allow 27994/tcp
  sudo ufw allow 24833/udp
  sudo ufw allow 28903
  ```

  (The last line, with no `/tcp` or `/udp`, opens both.)

On Fedora or other systems with firewalld, use `sudo firewall-cmd --permanent --add-port=443/tcp`
for each port (`/udp` for Hysteria2, both for Shadowsocks), then `sudo firewall-cmd --reload`.

## Step 8: Test it on this computer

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

## Step 9: Stop it from sleeping

A sleeping computer carries no traffic. On a server install there is usually nothing to do. On a
desktop or laptop:

- **Ubuntu desktop:** Settings → **Power** → **Automatic Suspend** → **Off**.
- **Any system, from the terminal:**

  ```bash
  sudo systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target
  ```

- **Laptop with the lid closed:** edit `/etc/systemd/logind.conf` with
  `sudo nano /etc/systemd/logind.conf`, set these lines (remove the `#` in front):

  ```
  HandleLidSwitch=ignore
  HandleLidSwitchExternalPower=ignore
  ```

  save (Ctrl + O, Enter, Ctrl + X), then `sudo systemctl restart systemd-logind`.

## Step 10: Forward the four ports on the router

In the router's admin page, find **Port forwarding** (also called **Virtual servers**, **NAT**, or
**Gaming**). Add one rule per line below, using **your** ports from Step 6 and this computer's address
from Step 4:

| Name | Protocol | External port | Internal port | Device / internal IP |
|---|---|---|---|---|
| Sarv-1 | TCP | (main port, usually 443) | same | this computer |
| Sarv-2 | TCP | (alternate REALITY port) | same | this computer |
| Sarv-3 | UDP | (Hysteria2 port) | same | this computer |
| Sarv-4 | TCP **and** UDP (or "Both") | (Shadowsocks port) | same | this computer |

Save or apply. Some routers need a restart.

**If port 443 is refused** ("port in use" or "reserved"), the router uses it for its own remote admin.
Turn off remote management in the router, or see "Your router or ISP will not give you port 443"
under Troubleshooting.

## Step 11: Test from outside your home (the real test)

This is the test that matters. Do it before sending anything to Iran.

1. Print the links:

   ```bash
   bash vpn3-setup/links-multi.sh --show
   ```

   The four lines starting with `vless://`, `vless://`, `hysteria2://` and `ss://` are the links.
2. Select them, copy, and paste them into Signal's **Note to Self** (Signal Desktop) or a WhatsApp chat
   with yourself. Over SSH, copy them from your SSH window.
3. On the phone, copy that message, open **Sarv VPN** and tap **Paste links**. Four servers appear,
   plus **Automatic**. Pasting again later replaces them rather than adding copies.
4. **Turn Wi-Fi off** so the phone uses mobile data.
5. Select **Automatic** and tap **Connect**.
6. Open **https://ipinfo.io** in the phone's browser. It should show **your home internet provider
   in Canada**, not your mobile carrier.
7. Also try each server on its own: Disconnect, select one, Connect, load a page. Do all four.

If one path fails only here (but passed Step 8), its port forward or firewall rule (Steps 10 and 7) is
the likely cause. If nothing works, see "Works at home but not from outside" under Troubleshooting.

## Step 12: Check it survives a restart

1. `sudo reboot`. **Do not log in.** Wait two minutes.
2. On the phone (mobile data), connect again. It should work, because the service starts before anyone
   logs in.
3. Log in and run `bash vpn3-setup/status-multi.sh`. It should say **RUNNING** and
   **Start at boot: on**.

## Step 13: Send the links to your brother

- **If you moved the keys in Step 5**, he needs nothing new, provided your home's public address is the
  same. `status-multi.sh` warns you if it is not.
- **Otherwise**, send him the links from Step 11 over **Signal or WhatsApp, never SMS or email**. In
  Sarv VPN he taps **Paste links**, then **Automatic**, then **Connect**. On an iPhone he can paste
  them into Streisand, V2Box or Hiddify. The Persian guide for him is
  [CLIENT_GUIDE.fa.md](CLIENT_GUIDE.fa.md).

Then delete the links from your own chats.

---

## Day to day

Run these from `~/VPN`.

```bash
bash vpn3-setup/status-multi.sh          # running? address changed? who is connected?
bash vpn3-setup/test-multi.sh            # checks all four paths on this computer
bash vpn3-setup/links-multi.sh --show    # rebuild the links with the current address and print them
bash vpn3-setup/stop-multi.sh            # stop (comes back at the next boot)
bash vpn3-setup/start-multi.sh           # start again
bash vpn3-setup/setup-multi.sh           # safe to run again; keeps the same keys and links
```

`start` and `stop` ask for your password while start-at-boot is on. The service also answers to
`sudo systemctl status sarv-server` and `sudo systemctl restart sarv-server`.

To get the latest scripts later: `cd ~/VPN && git pull`, then run `setup-multi.sh` again. sing-box
updates arrive with your normal `sudo apt upgrade`.

## Changing settings

**Use a name instead of the raw IP** (so links survive IP changes; get a free name at
https://www.duckdns.org and follow its Linux "cron" instructions to keep it updated):

```bash
SERVER_HOST=yourname.duckdns.org bash vpn3-setup/setup-multi.sh
```

**Change the website REALITY imitates** (if REALITY alone stops working in Iran; pick a big site that
opens in Iran without a VPN and supports TLS 1.3):

```bash
REALITY_SNI=www.example.com bash vpn3-setup/setup-multi.sh
```

After either one, resend the links.

**Change a port:** `nano ~/.sarv-server/state.env`, change `REALITY_PORT=` (or another `_PORT=`
line), save, then run `bash vpn3-setup/stop-multi.sh && bash vpn3-setup/start-multi.sh && bash vpn3-setup/links-multi.sh`.
Update the firewall (Step 7) and the router (Step 10), and resend the links.

**Turn start-at-boot on or off:**

```bash
bash vpn3-setup/autostart-multi.sh on
bash vpn3-setup/autostart-multi.sh off
```

## Where things are

| What | Where |
|---|---|
| Keys and settings | `~/.sarv-server/state.env` (and `h2-cert.pem`, `h2-key.pem`) |
| Links, subscription, client profile, QR codes | `~/.sarv-server/client/` |
| Server log | `~/.sarv-server/sing-box.log` |
| Start-at-boot service | `/etc/systemd/system/sarv-server.service` |

---

## Troubleshooting

**"Install sing-box manually."** Your system has no `apt`. Install sing-box from your distribution
(Step 3), then run setup again.

**"www.speedtest.net did not complete a TLS 1.3 handshake from here."** This computer could not reach
that site. Check the internet connection, or pick another site with `REALITY_SNI=` (see "Changing
settings").

**"Could not allow port 443."** `setcap` failed. Install it with `sudo apt install -y libcap2-bin` and
run setup again. Start-at-boot (Step 6) grants the permission by itself, so turning it on also fixes
this.

**"This Linux does not run systemd."** Start-at-boot needs systemd. Start the server by hand with
`start-multi.sh` after each boot, or add that command to your init system.

**"Server failed to start."** The setup prints the last log lines. Usually another program holds a
port; find it with `sudo ss -tulpn | grep :443` (use your port). Read the full log with
`tail -50 ~/.sarv-server/sing-box.log` or `sudo journalctl -u sarv-server -n 50`.

**"TCP 443 is already in use on this computer; using 8443."** Another program (often a web server
such as nginx or Apache) holds port 443. The server works on 8443, but 443 disguises better. Stop the
other program, change `REALITY_PORT=8443` back to `443` (see "Change a port").

**Status says "The public address changed since the links were made."** Your home internet address
changed. Run `bash vpn3-setup/links-multi.sh` and send the new links. A DuckDNS name (see "Changing
settings") stops this from happening.

**Works at home but not from outside.**
1. Check each rule in Step 10: right ports, right protocol (TCP vs UDP), right address.
2. Check this computer's address has not changed (`hostname -I`, Step 4).
3. Check the firewall (Step 7).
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

## Revoking the links (starting over)

If the links leak to someone you do not trust, make new keys. Everyone, including your brother, needs
the new links afterwards.

```bash
bash vpn3-setup/stop-multi.sh
rm ~/.sarv-server/state.env
bash vpn3-setup/setup-multi.sh
```

Ports and keys are new: update the firewall (Step 7) and the router (Step 10), and send the new links.

## Removing it completely

```bash
bash vpn3-setup/autostart-multi.sh off
bash vpn3-setup/stop-multi.sh
rm -rf ~/.sarv-server
sudo apt remove -y sing-box
```

Then delete the folder you downloaded the scripts into (`~/VPN` if you followed Step 3), remove the
four port-forwarding rules on the router, and any firewall rules from Step 7.
