# Network Debugging Runbooks

CLI diagnostic recipes tailored to this network's architecture.

## 1. Full Assumption & Drift Check

Run from a NixOS host on the Admin LAN (`10.0.1.0/24`) with `UNIFI_API_KEY` set in your environment:

```bash
UNIFI_API_KEY=... ./scripts/netcheck.sh
```

This runs:
1. Local Admin LAN checks (`scripts/netcheck.sh`)
2. UDM-SE OS, VLAN, routing, DNS, and firewall chain checks over one SSH session (`scripts/router-check.sh`)
3. Official local UniFi Network Integration API v1 checks — including verifying `UNIFI_API_KEY` is read-only (`HTTP 403` on a harmless write probe) (`scripts/unifi-api.sh`)

Optional environment variables:

- `UNIFI_API_KEY` — read-only UniFi Network Integration API key (required for `scripts/unifi-api.sh`).
- `UNIFI_SSH_TARGET=root@10.0.1.1` — override the SSH target if needed.
- `SITE_DOMAIN=<site>` — also assert the exact local domain configured on `br10` (`Default` VLAN).

## 2. Quick Local Sanity Checks (Admin LAN)

- **Verify LAN default route & gateway:** `ip route show default` (expected: `default via 10.0.1.1 ...`)
- **Verify per-interface DNS (distinguish LAN vs Tailscale):**
  - `resolvectl dns` (LAN interface → `10.0.1.1`; `tailscale0` → `100.100.100.100`)
  - `resolvectl domain` (LAN interface → `vadmin`)
- **Check gateway reachability & services:**
  - `ping -c 2 10.0.1.1`
  - `curl -skI --max-time 3 https://10.0.1.1/ | head -n 5`

## 3. Quick UDM-SE Checks via SSH (`ssh root@10.0.1.1`)

- **Model & firmware:** `ubnt-device-info summary`
- **Installed UniFi packages:** `dpkg-query -W 'unifi*'`
- **VLAN bridges & WAN link:** `ip -br addr` (check `eth8`, `br0`, `br10`, `br20`, `br30`)
- **WAN default route (policy routing):** `ip rule show` and `ip route show table 201`
- **DHCP pools & per-VLAN domains:** `grep -Eh '^(interface|dhcp-range|domain|dhcp-option)=' /run/dnsmasq.dhcp.conf.d/*.conf`
- **DNS sockets & upstream resolvers:** `ss -tlunp | grep -E ':(53|20201) '` and `cat /run/resolv.conf.d/main /run/resolv.conf.d/eth8` (expect `1.1.1.1`, `8.8.8.8`)
- **Zone-based firewall rules (iptables):** `iptables -S UBIOS_LAN_LAN_USER` and `iptables -S UBIOS_WAN_LAN_USER`
- **Port forwards (DNAT):** `iptables -t nat -S UBIOS_PREROUTING_USER_HOOK`

## 4. Common Troubleshooting Checks

- **Device on `NoT` (`10.0.20.0/24`) cannot reach the internet or another LAN host:** Expected by design (`Block all NoT` blocks `All IP Addresses`). Only NTP (`123`) and Home Assistant (`10.0.1.6` on `1883`/`8883`/`5683`) are allowed unless an explicit exception exists (see `docs/firewall.md`).
- **Device on `Default` (`10.0.10.0/24`) cannot reach a server on `Admin` (`10.0.1.0/24`):** `Block default to LAN` blocks new connections to `10.0.1.0/24` except `Admin Server IPs` (`10.0.1.5`–`.7`) on `Admin Ports` (`80`, `443`, `8123`, `32400`, `52380`, `1883`, `8883`, `5683`), Time Machine (`548` from Macs), Chromecasts, and Shield.
- **DNS works on LAN but fails for a VLAN domain (`vadmin`/`vnot`):** Check whether Tailscale MagicDNS (`100.100.100.100`) or `dnsmasq-main` (`10.0.1.1`) answered using `resolvectl query <name>` and confirm `/run/dnsmasq.dns.conf.d/main.conf` on the UDM-SE.
- **WAN / internet outage:** On the UDM-SE, check `eth8` link (`ip -br addr show eth8`), policy table 201 (`ip route show table 201`), and ping the upstream ISP gateway (`ping -c 2 192.168.0.1`) vs external IP (`ping -c 2 1.1.1.1`) to separate ISP modem/VLAN 30 `WAN-Transit` issues from upstream ISP or DNS issues.
