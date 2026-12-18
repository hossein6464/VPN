# 🌐 VPN2 — DNSTT DNS Tunnel Setup

> **For bypassing deep packet inspection (DPI)** in countries like Iran where Shadowsocks is blocked.
> DNSTT tunnels all VPN traffic through DNS queries, which are almost never blocked.

---

## How It Works

```
[Android Phone in Iran]
    ↓ DNS queries (port 53) — looks like normal DNS traffic
[ISP / DPI Firewall] — cannot detect it's a tunnel
    ↓
[Your DNS Domain (Cloudflare)] — resolves NS record to your server
    ↓
[Your VPS Server] — dnstt-server decodes DNS tunnel
    ↓ forwards to SSH (port 22)
[SSH Proxy] — acts as encrypted SOCKS proxy
    ↓
[Open Internet]
```

**Why this works**: Iran's DPI blocks Shadowsocks, WireGuard, and most VPN protocols by inspecting packet patterns. But DNS queries (port 53 UDP) must be allowed for the internet to function at all. DNSTT encodes tunnel data inside DNS queries to your domain, making it invisible to DPI.

---

## Prerequisites

You need **three things** before starting:

| What | Why | Cost |
|------|-----|------|
| **A Linux VPS** | Server to run DNSTT (must have port 53 open) | ~$5/month (DigitalOcean, Vultr, Hetzner) |
| **A domain name** | DNS records point to your server | ~$10/year (Namecheap, Cloudflare Registrar) |
| **Cloudflare account** | Manages your DNS records (free tier works) | Free |

> ⚠️ **DNSTT cannot run on macOS or WSL2** — it needs a dedicated Linux VPS with root access, systemd, iptables, and port 53 UDP accessible from the internet.

### Recommended VPS Providers

- **Hetzner** (cheapest, EU/US locations): https://www.hetzner.com/cloud
- **DigitalOcean**: https://www.digitalocean.com
- **Vultr**: https://www.vultr.com
- **OVH** (budget option): https://www.ovhcloud.com

Choose a location **outside Iran and outside China** — US, Canada, Germany, Netherlands are good choices.

---

## Step 1: Buy a Domain & Set Up Cloudflare

### 1a. Buy a domain

Buy a cheap domain from any registrar. The domain itself doesn't matter — `mycoolvpn.com`, `randomword123.xyz`, anything works.

### 1b. Add domain to Cloudflare

1. Create a free account at https://dash.cloudflare.com
2. Click **"Add a site"** → enter your domain
3. Choose the **Free** plan
4. Cloudflare will give you two nameservers (e.g., `anna.ns.cloudflare.com`)
5. Go to your domain registrar and **change the nameservers** to Cloudflare's
6. Wait for DNS propagation (5 min – 24 hours)

### 1c. Create DNS records

In Cloudflare dashboard → **DNS** → **Records**:

**Record 1 — A Record** (points a subdomain to your server):

| Field | Value |
|-------|-------|
| Type | `A` |
| Name | `dns` |
| IPv4 address | Your VPS IP (e.g., `203.0.113.55`) |
| Proxy status | **DNS only** (grey cloud ☁️, NOT orange) |

This creates: `dns.yourdomain.com → 203.0.113.55`

**Record 2 — NS Record** (delegates a subdomain to your server for DNS):

| Field | Value |
|-------|-------|
| Type | `NS` |
| Name | `a` |
| Nameserver | `dns.yourdomain.com` |

This creates: `a.yourdomain.com` → handled by `dns.yourdomain.com`

> ⚠️ **Important**: The NS record name should be short (single letter like `a` is ideal). The "Nameserver" value must be the A record you just created.

> ⚠️ **Proxy status for the A record MUST be "DNS only"** (grey cloud). If it's proxied (orange cloud), DNSTT won't work.

---

## Step 2: Set Up the VPS Server

### 2a. SSH into your VPS

```bash
ssh root@YOUR_VPS_IP
```

### 2b. (Optional) Clone this repo

```bash
apt update && apt install -y git
git clone https://github.com/YOUR_USERNAME/VPN.git
cd VPN
```

### 2c. Run the DNSTT setup script

**Option A — Using our wrapper script** (recommended):

```bash
sudo bash vpn2-setup/setup-dnstt-server.sh
```

**Option B — Using the upstream dnstt-deploy script directly**:

```bash
bash <(curl -Ls https://raw.githubusercontent.com/bugfloyd/dnstt-deploy/main/dnstt-deploy.sh)
```

### 2d. When prompted, enter:

| Prompt | What to enter |
|--------|---------------|
| Nameserver subdomain | Your NS record domain: `a.yourdomain.com` |
| MTU value | Just press Enter (keep default `1232`) |
| Tunnel mode | Enter `2` (SSH mode) |

### 2e. Save the public key!

At the end, the script displays a **public key**. **Copy and save it** — you need it for the Android client.

It looks something like:
```
b1d4a03f2c8e7...long hex string...9f3e2a1c
```

### 2f. Create an SSH user for clients

```bash
sudo bash vpn2-setup/create-ssh-user.sh
```

Or manually:

```bash
sudo useradd -m -s /bin/bash vpnuser
sudo passwd vpnuser
# Enter a password — share this with the person connecting
```

---

## Step 3: Verify Server is Running

```bash
sudo bash vpn2-setup/status-dnstt.sh
```

Or check manually:

```bash
systemctl status dnstt-server
```

You should see **Active: active (running)**.

Also verify port 53 is being redirected:

```bash
sudo iptables -t nat -L PREROUTING -n | grep 5300
```

You should see a `REDIRECT` rule from port 53 to 5300.

---

## Step 4: Android Client Setup (NetMod VPN)

### 4a. Download NetMod VPN

Download the APK from the developer's channel:

https://uploadb.me/qagphdejj8ar/Version3.2.8.611-Universal.apk.html.html

> ⚠️ After downloading, **rename the file**: remove the `.html` extension from the end so it ends in `.apk`, then install it.

Alternative: Search for "NetMod VPN" in the Telegram channel: https://t.me/+AgyPf3dsXJIwOTcx

### 4b. Configure DNSTT + SSH connection

1. Open NetMod VPN
2. Tap the **➕** button
3. Select **DNSTT + SSH** (last option)
4. Fill in:

| Field | Value | Example |
|-------|-------|---------|
| **Remarks** | Any name you want | `My VPN` |
| **DNS Address** | A public DNS IP | `8.8.8.8` or `1.1.1.1` |
| **Nameserver** | Your NS record domain | `a.yourdomain.com` |
| **PublicKey** | The key from Step 2e | `b1d4a03f2c8e7...` |
| **Username** | SSH username from Step 2f | `vpnuser` |
| **Password** | SSH password from Step 2f | (the password you set) |

5. Save the configuration
6. Tap the **connect** button

### 4c. Verify connection

Open a browser and go to https://whatismyip.com — it should show your **VPS server's IP**, not your local IP.

---

## Step 5: Managing the DNSTT Server

### Start / Stop / Status

```bash
# Using our scripts
sudo bash vpn2-setup/start-dnstt.sh
sudo bash vpn2-setup/stop-dnstt.sh
sudo bash vpn2-setup/status-dnstt.sh

# Or using systemctl directly
sudo systemctl start dnstt-server
sudo systemctl stop dnstt-server
sudo systemctl status dnstt-server
```

### View logs

```bash
sudo journalctl -u dnstt-server -f
```

### Show saved config & public key

```bash
cat /etc/dnstt/dnstt-server.conf
cat /etc/dnstt/*.pub
```

### The server auto-starts on boot

The dnstt-deploy script creates a systemd service that starts automatically after reboot. No action needed.

---

## Troubleshooting

| Problem | Solution |
|---------|----------|
| Client can't connect | Verify DNS records are correct: `dig a.yourdomain.com NS` should return `dns.yourdomain.com` |
| DNS record not resolving | Wait for propagation (up to 24h). Make sure A record proxy is OFF (grey cloud) |
| Port 53 in use on server | Stop systemd-resolved: `sudo systemctl stop systemd-resolved` then re-run setup |
| `dnstt-server` crashes | Check logs: `journalctl -u dnstt-server -n 50` |
| SSH connection refused | Make sure `sshd` is running: `systemctl status sshd` |
| SSH password rejected | Verify the user exists: `id vpnuser`, reset password: `sudo passwd vpnuser` |
| Very slow speeds | Normal for DNS tunneling — DNS has overhead. Try changing the DNS Address in the client (try `1.1.1.1`, `8.8.8.8`, `9.9.9.9`) |
| Works for a while then stops | Iran may be throttling DNS to your domain. Try a different domain or DNS provider |

### Testing DNS records

From any machine:

```bash
# Check A record
dig dns.yourdomain.com A

# Check NS record  
dig a.yourdomain.com NS

# Test DNSTT server is responding (from a different machine)
dig @YOUR_VPS_IP -p 53 test.a.yourdomain.com
```

---

## VPN1 vs VPN2 — When to Use Which

| | VPN1 (Shadowsocks) | VPN2 (DNSTT) |
|---|---|---|
| **Speed** | Fast | Slow (DNS overhead) |
| **Setup** | Easy (one script) | Complex (domain + VPS + DNS) |
| **Works in Iran** | ❌ Blocked by DPI | ✅ DNS traffic allowed |
| **Works in Canada/US** | ✅ | ✅ (but overkill) |
| **Server** | Any machine (Mac/Win/Linux) | Linux VPS only |
| **Client** | v2rayNG, Shadowrocket, etc. | NetMod VPN only |
| **Cost** | Free (your own machine) | ~$5/month VPS + ~$10/year domain |

**Recommendation**: Use VPN1 (Shadowsocks) for countries without aggressive DPI. Use VPN2 (DNSTT) specifically for Iran, China, or similar.

---

## Security Notes

- **Never share your private key** (`/etc/dnstt/*.key`) — only share the public key
- Share SSH credentials via encrypted messaging (Signal, Telegram, WhatsApp)
- Use strong SSH passwords or consider SSH key-based auth
- The VPS provider can see all your traffic — choose a trustworthy provider
- Consider running the VPS in a privacy-friendly jurisdiction (Netherlands, Iceland, Switzerland)

