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

macOS or Linux:

```bash
bash vpn3-setup/setup-multi.sh
```

Windows: open Ubuntu (WSL2) and run the same command. It prints the PowerShell commands Windows needs.
Windows 11 with mirrored networking carries all four paths; Windows 10 can only forward TCP, so
Hysteria2 will not work there (the other three will).

Then, once:

1. **Forward the four ports** the script prints from your router to this computer.
2. **Test from outside your home network** (phone on mobile data, Wi-Fi off) before sending anything to Iran.
3. **Send the client files** in `~/.sarv-server/client/` over Signal or WhatsApp, never SMS or email:
   `subscription.txt` (one block to paste) or `links.txt`.

## Day to day

```bash
bash vpn3-setup/status-multi.sh    # running? address changed? who is connected?
bash vpn3-setup/start-multi.sh     # start (also keeps a Mac awake while it runs)
bash vpn3-setup/stop-multi.sh
bash vpn3-setup/test-multi.sh      # checks all four paths on this computer
bash vpn3-setup/links-multi.sh     # rebuild the client files, e.g. after your IP changed
```

## Things that will go wrong, and what to do

**Your home IP changes.** `status-multi.sh` warns when it has. Run `links-multi.sh` and send the new
block; pasting it into Sarv VPN replaces the old servers. To stop this happening, get a free dynamic-DNS
name (DuckDNS, No-IP) and run `SERVER_HOST=yourname.duckdns.org bash vpn3-setup/setup-multi.sh` once.
The name itself can be blocked by DNS tampering, so keep the raw IP as a fallback.

**The computer sleeps or reboots.** The server stops. On a Mac the start script holds the machine awake,
but a closed laptop lid or a power cut still ends it. Start it again with `start-multi.sh`.

**Everything stops working at once from Iran.** Either the address was blocked or a shutdown is in
progress. Blocks on an address have been reported to lift after a day to a week. Restarting the modem
often gets a new address from a home ISP; then run `links-multi.sh`.

**Only REALITY stops working.** The camouflage website may have been blocked in Iran. Pick another large
site that is reachable there without a VPN and supports TLS 1.3:
`REALITY_SNI=www.example.com bash vpn3-setup/setup-multi.sh`, then resend the links.

**Your ISP blocks inbound port 443.** Edit `REALITY_PORT` in `~/.sarv-server/state.env`, run
`start-multi.sh` after `stop-multi.sh`, then `links-multi.sh`.

## Safety

- The server refuses to connect clients to private addresses, so nobody with the links can reach your
  router or other devices at home. `test-multi.sh` checks this.
- Websites your brother visits see your home IP address. What he does online appears to come from you.
- The links are the keys. Anyone holding them can use your connection. To revoke them, delete
  `~/.sarv-server/state.env` and run setup again.

## If the home server is not enough

`vpn2-setup/` (DNSTT) tunnels through DNS queries. It is slow, needs a rented Linux server and a domain,
and is worth setting up only as a spare for periods when ordinary connections are cut. See `DNSTT_SETUP.md`.
