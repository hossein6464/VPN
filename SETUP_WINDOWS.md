# Shabtab Home server on Windows: step by step

This guide sets up the multi-protocol VPN server (VLESS + REALITY, Hysteria2, Shadowsocks 2022) on a
Windows 10 or 11 PC at home, so your brother in Iran can connect through it. It needs no WSL and no
programming. Follow the steps in order.

Other systems: [SETUP_MACOS.md](SETUP_MACOS.md), [SETUP_LINUX.md](SETUP_LINUX.md).
Background on why the server works this way: [MULTI_SETUP.md](MULTI_SETUP.md).

---

## What you need

- A Windows 10 or 11 PC that can **stay on and plugged in** all the time. A desktop is best; a laptop
  works if the lid stays open.
- A Windows account that is an **Administrator** (the default for the first account on a PC).
- The **router's admin page** login (often printed on a sticker on the router).
- Your phone with the **Shabtab** app, to test from outside before anything goes to Iran.
- About 30 minutes.

---

## Step 1: Decide: new server or moving the old one?

- **Moving the server from another computer (the Mac):** your brother already has links. If you
  bring the old keys along, **his links keep working and you send nothing new**. Do Step 3.
- **Brand-new server:** skip Step 3. You will send him new links at the end.

## Step 2: Download the scripts

1. On the Windows PC, open this link in a browser. It downloads a ZIP of the repository:
   **https://github.com/hossein6464/VPN/archive/refs/heads/main.zip**
2. Open **Downloads**, right-click **VPN-main.zip** → **Extract All…** → **Extract**.
   Do not run anything from inside the ZIP without extracting it first.
3. Move the extracted **VPN-main** folder somewhere permanent, for example `C:\VPN-main`.
   The server itself is installed elsewhere, but keep this folder: its double-click files are how you
   manage the server.

The repository holds only scripts. Your keys are never in it.

## Step 3 (only when moving): bring the old keys

On the **old computer**, the keys are in the folder `.sarv-server` in your home folder:

- **Mac:** in Finder press **Cmd + Shift + G**, type `~/.sarv-server`, press Enter.
- **Linux:** `~/.sarv-server` (show hidden files with Ctrl + H).

Copy these files onto a **USB stick**. Do not email them or send them through a chat app: they
are the keys to your connection.

- `state.env`
- `h2-cert.pem`
- `h2-key.pem`
- `updates.env` and `updates-key.pem`, if they are there (link updates)

On the **Windows PC**:

1. Open File Explorer and go to `C:\Users\<your name>` (type `%USERPROFILE%` in the address bar).
2. Create a new folder named **`.sarv-server`** (with the dot at the front). If Windows refuses the
   name, type `.sarv-server.` (with a dot at the end too); Windows removes the last dot.
3. Copy the files from the USB stick into that folder.

Setup finds them there and imports them in Step 4. Afterwards you can delete that folder and wipe the
USB stick; setup keeps its own protected copy.

**Stop the old server** before going on, so two computers do not answer with the same keys:
on the Mac run `bash vpn3-setup/stop-multi.sh`, or turn its auto-start off with
`bash vpn3-setup/autostart-multi.sh off`.

## Step 4: Run the setup

1. Open `C:\VPN-main\vpn3-setup\windows\`.
2. Double-click **`Setup Shabtab Home.cmd`**.
3. If a blue **"Windows protected your PC"** box appears, click **More info** → **Run anyway**.
   (It appears because the file came from the internet.)
4. When Windows asks **"Do you want to allow this app to make changes to your device?"**, click **Yes**.
5. A black window opens and works for a minute. It:
   - downloads the official sing-box program for Windows and checks its fingerprint;
   - imports the keys from Step 3, or creates new ones;
   - opens Windows Firewall for exactly the server's ports;
   - sets the server to start **every time Windows starts, before anyone signs in**, and to restart
     itself within 5 minutes if it ever stops.
6. It asks: **"A sleeping PC cannot carry traffic. Never sleep while plugged in? [Y/n]"**.
   Press **Enter** (yes). The screen still turns off; the PC just stays awake.
7. It ends with **SERVER IS READY** and a list like this:

   ```
   Forward these ports on your router to this computer (192.168.1.23):
     TCP 443        VLESS + REALITY (main, the strongest path)
     TCP 27994      VLESS + REALITY (alternate port)
     UDP 24833      Hysteria2 (fast when the carrier lets UDP through)
     TCP+UDP 28903  Shadowsocks 2022
   ```

   **Write down the four ports and the address in brackets.** Your numbers will differ from these.
   When you moved the keys, the ports are the same as on the old computer.
8. Press any key to close the window.

If the window shows a red **[X]** line instead, see **Troubleshooting** below.

## Step 5: Test it on the PC

Double-click **`Test Shabtab Home.cmd`** (click Yes again). You should see:

```
[OK]  reality-main
[OK]  reality-alt
[OK]  hysteria2
[OK]  ss2022
[OK]  home network (192.168.1.1) is not reachable through the VPN
```

The last line confirms that someone using the VPN cannot reach your router or other devices at home.

## Step 6: Give the PC a fixed address on your network

The router has to know which device to send VPN traffic to. Most routers hand out addresses that can
change after a restart, which would silently break the forwarding in Step 7.

1. Open the router's admin page. It is usually **http://192.168.1.1**, **http://192.168.0.1** or
   **http://10.0.0.1** (the first three parts match the PC's address from Step 4).
2. Find **DHCP reservation**, **Static lease**, **Address reservation** or **Reserved IP** (often
   under LAN, Network or Advanced).
3. Reserve the PC's current address (from Step 4) for this PC. It is listed by its name or its MAC
   address.

## Step 7: Forward the four ports on the router

In the router's admin page, find **Port forwarding** (also called **Virtual servers**, **NAT**, or
**Gaming**). Add one rule per line below, using **your** ports from Step 4 and the PC's address:

| Name | Protocol | External port | Internal port | Device / internal IP |
|---|---|---|---|---|
| Sarv-1 | TCP | (main port, usually 443) | same | the PC |
| Sarv-2 | TCP | (alternate REALITY port) | same | the PC |
| Sarv-3 | UDP | (Hysteria2 port) | same | the PC |
| Sarv-4 | TCP **and** UDP (or "Both") | (Shadowsocks port) | same | the PC |

Save or apply. Some routers need a restart.

**If port 443 is refused** ("port in use" or "reserved"), the router uses it for its own remote admin.
Turn off remote management in the router, or see "Your router or ISP will not give you port 443"
under Troubleshooting.

## Step 8: Test from outside your home (the real test)

This is the test that matters. Do it before sending anything to Iran.

1. Double-click **`Show Shabtab Links.cmd`**. It prints four lines starting with `vless://`,
   `vless://`, `hysteria2://` and `ss://`.
2. Get them onto your phone privately: select the four lines with the mouse, press **Enter** (or
   Ctrl + C) to copy, and paste them into Signal's **Note to Self** or a WhatsApp chat with yourself.
3. On the phone, copy that message, open **Shabtab** and tap **Paste links**. Four servers appear,
   plus **Automatic**. Pasting again later replaces them rather than adding copies.
4. **Turn Wi-Fi off** so the phone uses mobile data.
5. Select **Automatic** and tap **Connect**.
6. Open **https://ipinfo.io** in the phone's browser. It should show **your home internet provider
   in Canada**, not your mobile carrier.
7. Also try each server on its own: Disconnect, select one, Connect, load a page. Do all four.

If one path fails only here (but passed Step 5), its port forward in Step 7 is the likely cause. If
nothing works, see "Works at home but not from outside" under Troubleshooting.

## Step 9: Check it survives a restart

1. Restart Windows. **Do not sign in.** Wait two minutes.
2. On the phone (mobile data), connect again. It should work, because the server starts before anyone
   signs in.
3. Sign in and double-click **`Shabtab Home Status.cmd`**. It should say **RUNNING** and
   **Start at boot: on**.

## Step 10: Set up DuckDNS (recommended)

Your home's public IP address changes from time to time (after a router restart, or when your ISP
feels like it). Every time it does, the links stop working until you send new ones, which is hard to
do while Iran's internet is disrupted. A free **DuckDNS name** fixes that: the links use a name like
`myhome.duckdns.org`, and this computer keeps the name pointing at your home every 5 minutes.

1. Go to **https://www.duckdns.org** and sign in (with Google, GitHub or another account it offers).
2. Under **domains**, type a name and click **add domain**. Pick something that says nothing about you
   or your brother (not your name, not "vpn"). Only lowercase letters, numbers and `-`.
3. At the top of the page, next to **token**, copy the token (it looks like `a1b2c3d4-...`). Keep it
   private: it controls the name.
4. Double-click **`Set Up DuckDNS.cmd`** in `C:\VPN-main\vpn3-setup\windows\` and click Yes. (To paste in that black window, right-click.)
5. Type the name (just the part before `.duckdns.org`) and press Enter, then paste the token and press
   Enter. The token stays hidden while you type or paste.
6. You should see:

   ```
   myhome.duckdns.org now points at 203.0.113.45
   It is updated every 5 minutes and when Windows starts.
   The links now use myhome.duckdns.org instead of the IP address.
   ```

The links have changed this once, so send the new ones in the next step (`Show Shabtab Links.cmd`). From then on
they keep working when your IP changes.

**Moving from another computer that already used DuckDNS?** Turn it off on the old one first
(on a Mac or Linux: `bash vpn3-setup/ddns-multi.sh off`; on Windows: `powershell -ExecutionPolicy Bypass -File "C:\VPN-main\vpn3-setup\windows\sarv-server.ps1" ddns-off` in an Administrator PowerShell), then do this step on the new one with the same name and token. Your brother's links stay
the same if the name is the same.

**One caveat:** if Iran ever blocks or tampers with DuckDNS names, name-based links stop resolving
while the raw IP still works. Keep a backup: see "If the DuckDNS name stops working in Iran" under
Troubleshooting.

## Step 11: Turn on link updates (recommended)

DuckDNS covers a new IP address. It does not cover a blocked port, new keys or a blocked DuckDNS name.
With link updates on, this computer leaves its current links, **encrypted and signed**, on four public
message servers (ntfy). When Shabtab cannot connect, it looks there, takes the new links and tries
again by itself.

1. Double-click **`Turn On Link Updates.cmd`** in `C:\VPN-main\vpn3-setup\windows\` and click Yes.
2. Each of the four places should say `ok`. One that fails is not a problem; it is tried again later.
3. Send the links as in Step 12. There is now a **fifth line that starts with `sarv://`**. It tells the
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
- **Only one computer should do this.** If you move the server, turn it off on the old one (in an Administrator PowerShell: `powershell -ExecutionPolicy Bypass -File "C:\VPN-main\vpn3-setup\windows\sarv-server.ps1" updates-off`),
  bring `updates.env` and `updates-key.pem` along (Step 3), and do this step on the new one.

## Step 12: Send the links to your brother

- **If you moved the keys in Step 3** and did not just switch to DuckDNS in Step 10, he needs nothing
  new, provided your home's public address is the same. `Shabtab Home Status.cmd` warns you if it is not.
- **Otherwise**, send him all the links from `Show Shabtab Links.cmd`, over **Signal or WhatsApp,
  never SMS or email**. In Shabtab he taps **Paste links**, then **Automatic**, then **Connect**.
  On an iPhone he can paste them into Streisand, V2Box or Hiddify. The Persian guide for him is
  [CLIENT_GUIDE.fa.md](CLIENT_GUIDE.fa.md).

Then delete the links from your own chats.

Ask him to turn on Android's kill switch once, so nothing goes out unprotected while the VPN
reconnects: Settings → Network & internet → VPN → ⚙️ next to Shabtab → turn on **Always-on VPN**
and **Block connections without VPN**. The Persian guide has the steps, including Samsung's menu
names. With it on, apps he set to bypass the VPN (bank apps) get no internet until he turns
**Block connections without VPN** off again.

---

## Day to day

Everything is in `C:\VPN-main\vpn3-setup\windows\`. Each file asks for Administrator permission.

| Double-click | What it does |
|---|---|
| `Shabtab Home Status.cmd` | Running? Has your public address changed? DuckDNS updating? Who is connected right now? |
| `Set Up DuckDNS.cmd` | Sets up (or changes) the DuckDNS name; see Step 10 |
| `Turn On Link Updates.cmd` | Lets the app pick up new links by itself; see Step 11 |
| `Test Shabtab Home.cmd` | Checks all four paths on this PC |
| `Show Shabtab Links.cmd` | Rebuilds the links with the current public address and prints them |
| `Shabtab Home Stop.cmd` | Stops it **for up to 5 minutes**; it comes back by itself (see Uninstall to stop it for good) |
| `Shabtab Home Start.cmd` | Starts it now instead of waiting |
| `Setup Shabtab Home.cmd` | Safe to run again at any time; it keeps the same keys and links |
| **Shabtab Home** on the desktop | The same as `Shabtab Home Status.cmd`; setup puts it there |
| `Uninstall Shabtab Home.cmd` | Removes auto-start and the firewall rules; keeps the keys |

You do not need to do anything after Windows Update restarts; the server comes back on its own.

## Changing settings

These need an **Administrator PowerShell**: right-click the **Start** button → **Terminal (Admin)** or
**Windows PowerShell (Admin)**. Each command re-runs setup with the same keys.

**DuckDNS name:** see Step 10. To stop using it (the links go back to the raw IP, so resend them):

```powershell
powershell -ExecutionPolicy Bypass -File "C:\VPN-main\vpn3-setup\windows\sarv-server.ps1" ddns-off
```

**Change the website REALITY imitates** (if REALITY alone stops working in Iran; pick a big site that
opens in Iran without a VPN):

```powershell
powershell -ExecutionPolicy Bypass -File "C:\VPN-main\vpn3-setup\windows\sarv-server.ps1" setup -RealitySni www.example.com
```

**Import keys from another folder** (e.g. straight from the USB stick):

```powershell
powershell -ExecutionPolicy Bypass -File "C:\VPN-main\vpn3-setup\windows\sarv-server.ps1" setup -ImportFrom E:\sarv-server
```

After any of these, resend the links (`Show Shabtab Links.cmd`).

**Change a port:** open Notepad as Administrator (Start → type Notepad → right-click → Run as
administrator), open `C:\ProgramData\Sarv-Server\state.env`, change `REALITY_PORT=` (or another
`_PORT=` line), save, run `Setup Shabtab Home.cmd`, update the router (Step 7) and resend the links.

## Where things are

| What | Where |
|---|---|
| Keys, config, log | `C:\ProgramData\Sarv-Server\` (only Administrators can open it) |
| Links and client profile | `C:\ProgramData\Sarv-Server\client\` |
| Server log | `C:\ProgramData\Sarv-Server\sing-box.log` |
| sing-box program | `C:\ProgramData\Sarv-Server\bin\sing-box.exe` |
| Auto-start | Task Scheduler → Task Scheduler Library → **Sarv VPN Server** |
| DuckDNS updater | Task Scheduler → **Sarv DuckDNS**; settings in `C:\ProgramData\Sarv-Server\ddns.env`, last result in `ddns.last` |
| Link updates | Task Scheduler → **Sarv Link Updates**; settings in `C:\ProgramData\Sarv-Server\updates.env`, signing key in `updates-key.pem`, last result in `updates.last` |
| Firewall rules | Windows Defender Firewall → Inbound Rules → group **Sarv VPN Server** |

`C:\ProgramData` is hidden: type the path into File Explorer's address bar. If Explorer says you do
not have permission, click **Continue**.

---

## Troubleshooting

**"Run this as Administrator."** Double-click the `.cmd` files rather than the `.ps1`, and click Yes
when asked. Your Windows account must be an Administrator.

**Nothing happens, or the window flashes and closes.** Right-click the `.cmd` file → **Run as
administrator**.

**"Downloaded sing-box does not match the expected checksum."** The download was damaged or tampered
with, so setup refused to install it. Try again later or from another network.

**Setup cannot download at all.** The PC needs to reach github.com. Check the internet connection and
any proxy or parental-control software.

**Your antivirus deletes or blocks sing-box.exe.** Some antivirus products flag VPN tools. Restore it
and add an exception for `C:\ProgramData\Sarv-Server\bin\sing-box.exe`, then run setup again.

**"TCP 443 is already in use on this computer; using 8443."** Another program (IIS, another VPN or a
game launcher) holds port 443. The server works on 8443, but 443 disguises better. Stop the other
program, change `REALITY_PORT=8443` back to `REALITY_PORT=443` (see "Change a port"), and run setup.

**"Server failed to start."** The window shows the last lines of the log. The most common cause is a
port taken by another program. Run `Shabtab Home Status.cmd`, or read `sing-box.log`.

**Status says "The public address changed since the links were made."** Your home internet address
changed (it happens after router restarts or ISP maintenance). Run `Show Shabtab Links.cmd` and send the
new links. Setting up DuckDNS (Step 10) stops this from happening.

**"DuckDNS refused the update."** The name is not in your DuckDNS account, or the token is wrong. Check
both at https://www.duckdns.org (copy the token again; type only the part before `.duckdns.org`).

**Status shows "Dynamic DNS" with an old last update, or an error.** The PC could not reach DuckDNS
(check the internet), or the token was regenerated on the DuckDNS site. Run `Set Up DuckDNS.cmd`
again with the current token.

**If the DuckDNS name stops working in Iran** (all four paths fail for your brother while your phone
test on mobile data still works), Iran may be tampering with the name. Send him links that use the raw
IP as a backup: in an Administrator PowerShell run
`powershell -ExecutionPolicy Bypass -File "C:\VPN-main\vpn3-setup\windows\sarv-server.ps1" links -Show -ServerHost <your public IP>`
(the public IP is in `Shabtab Home Status.cmd`'s "last update" line). Pasting them adds nothing
twice: they have the same server names, so they replace the name-based ones on his phone. Afterwards
run `Show Shabtab Links.cmd` to put the name-based files back.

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
1. Check each rule in Step 7: right ports, right protocol (TCP vs UDP), right PC address.
2. Check the PC's address has not changed (Step 6).
3. **Check for CGNAT.** Compare the "WAN" or "Internet" address on the router's status page with the
   "Public address" in `Shabtab Home Status.cmd`. If they differ, or the router's starts with `100.64`
   to `100.127`, your ISP shares one address between many homes and nobody can reach you from outside.
   Call the ISP and ask for a **public IPv4 address** (often free, sometimes a small fee).
4. Some ISPs block incoming connections on port 443. The alternate REALITY port still works if so.

**Your router or ISP will not give you port 443.** Use the alternate port only, or change
`REALITY_PORT` to another port, for example `8443` (see "Change a port").

**Only Hysteria2 fails from outside.** Many mobile carriers, and many in Iran, drop UDP. That is
expected; the other three paths cover it.

**Everything stopped working from Iran at once, but your phone test still works.** The address may be
blocked inside Iran, or Iran may be in an internet shutdown. Blocks on an address have lifted after a
day to a week. Restarting your modem may give you a new address; then resend the links.

**The PC went to sleep anyway.** Settings → System → Power → set **When plugged in, put my device to
sleep after** to **Never**. On a laptop, Control Panel → Power Options → **Choose what closing the lid
does** → **Do nothing** when plugged in.

## Revoking the links (starting over)

If the links leak to someone you do not trust, make new keys. Everyone, including your brother, needs
the new links afterwards.

1. Run `Uninstall Shabtab Home.cmd`.
2. Delete `state.env`, `updates.env` and `updates-key.pem` in `C:\ProgramData\Sarv-Server\` (click
   Continue if asked for permission). Also delete the folder `C:\Users\<your name>\.sarv-server` if you
   made it in Step 3, or setup imports the old keys again.
3. Run `Setup Shabtab Home.cmd`. Ports and keys are new: update the router (Step 7).
4. If you use link updates, run `Turn On Link Updates.cmd` again.
5. Send the new links **by hand**. Link updates cannot do it this time: whoever has the old links could
   read them there too.

## Removing it completely

1. Run `Uninstall Shabtab Home.cmd`.
2. Delete `C:\ProgramData\Sarv-Server` and the `VPN-main` folder.
3. Remove the four port-forwarding rules on the router.
4. Optional: put sleep back in Settings → System → Power.
