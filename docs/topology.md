# Network Topology

_Focuses on network structure, hardware roles, VLANs, routing, and DNS rather than individual client devices._

## Gateway / Router

- **Model:** UniFi Dream Machine SE (`UDM-SE`, family `UDM`, Subsystem ID `ea2c`)
- **Software:** UniFi OS `5.1.35` (`unifi-core 5.1.132`, Debian GNU/Linux 11 Bullseye), UniFi Network `10.6.109` (`unifi-native 10.6.109-36013-1`)
- **Management interfaces:**
  - SSH on `10.0.1.1:22` (`root@10.0.1.1`)
  - HTTPS Web UI & official Integration API v1 on `10.0.1.1:443` (`/proxy/network/integration/v1/...`, `nginx`, self-signed TLS)
- **Physical ports & interfaces:**
  - `eth0`–`eth7` (`switch0`): 8-port integrated PoE switch (`switch0.1`, `switch0.10`, `switch0.20`, `switch0.30`)
  - `eth8` (WAN1, 2.5GbE RJ45): `UP`, `192.168.0.7/24` (behind upstream ISP router/modem at `192.168.0.1`)
  - `eth9` (WAN2, 10G SFP+): `DOWN` (configured for failover table `202.eth9`)
  - `eth10` (LAN, 10G SFP+): `DOWN` (tagged subinterfaces `eth10.10`, `eth10.20`, `eth10.30` provisioned)

## UniFi Infrastructure Backbone

All adopted UniFi infrastructure (7 devices total) is managed on the `Admin` VLAN (`10.0.1.0/24`):

- **Gateway (1):** `UDM-SE` (FW `5.1.35`)
- **Switches (2):**
  - Primary PoE switch: `US 24 PoE 250W` (FW `7.6.11`)
  - Secondary PoE switch: `USW Ultra 60W` (FW `2.1.8`)
- **Access Points (4):**
  - 1× `U7 Pro` (Wi-Fi 7 tri-band 2.4/5/6 GHz, FW `8.8.16`)
  - 2× `AC Pro` (Wi-Fi 5 dual-band, FW `6.8.2`)
  - 1× `AC IW` (In-Wall Wi-Fi 5 AP + integrated switch ports, FW `6.8.2`)

## VLANs & Subnets

| VLAN ID | Bridge / Switch IF | UniFi Name | Management | Firewall Zone | Subnet (CIDR) | Gateway & DNS | DHCP Pool (24h) | Local Domain | mDNS | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `1` | `br0` (`switch0.1`) | `Admin` | `GATEWAY` | `Internal` | `10.0.1.0/24` | `10.0.1.1` | `10.0.1.6`–`.254` | `vadmin` | ON | Native/default VLAN; manages UniFi gear & servers; cellular backup ON |
| `10` | `br10` (`switch0.10`) | `Default` | `GATEWAY` | `Internal` | `10.0.10.0/24` | `10.0.10.1` | `10.0.10.6`–`.254` | `<site>` | ON | Primary user LAN (internet allowed, isolated from other VLANs except allowed services) |
| `20` | `br20` (`switch0.20`) | `NoT` | `GATEWAY` | `Internal` | `10.0.20.0/24` | `10.0.20.1` | `10.0.20.6`–`.254` | `vnot` | OFF | Network of Things (no internet, isolated from other VLANs except NTP & Home Assistant) |
| `30` | `br30` (`switch0.30`) | `WAN-Transit` | `UNMANAGED` | _None (L2)_ | _None_ | _None_ | _None_ | _None_ | N/A | L2-only VLAN carrying upstream WAN transit across switches |

All three `GATEWAY` VLANs have `pingConflictDetectionEnabled: true`, `isolationEnabled: false` (isolation is enforced via firewall policies — see `docs/firewall.md`), and `internetAccessEnabled: true`.

## Routing & IPv6

- **IPv6:** Disabled across WAN and all VLANs (link-local `fe80::/64` only).
- **WAN Policy Routing (`ip rule`):**
  - `main` table holds directly connected VLAN subnets (`10.0.1.0/24`, `10.0.10.0/24`, `10.0.20.0/24`) and WAN1 subnet (`192.168.0.0/24`).
  - Default traffic falls through to policy table `201.eth8`: `default via 192.168.0.1 dev eth8 proto dhcp metric 200`.
  - Failover WAN2 policy table `202.eth9` is defined (`fwmark 0x1c0000/0x7e0000`), and blackhole table `251.blackhole` exists (`fwmark 0x10000/0x10000`).
- **Gateway VPN:** No active WireGuard interfaces on the UDM-SE.

## DNS Architecture

- **Two `bind-to-device` `dnsmasq` instances on the UDM-SE:**
  - `dnsmasq-main` on TCP/UDP `:53` (`--resolv-file=/run/resolv.conf.d/main`, `--conf-file=/run/dnsmasq.dns.conf.d/main.conf`, `--conf-dir=/run/dnsmasq.dhcp.conf.d/`).
  - `dnsmasq-eth8` on TCP/UDP `:20201` (`--resolv-file=/run/resolv.conf.d/eth8`, `--conf-file=/run/dnsmasq.dns.conf.d/eth8.conf`); `UBIOS_WF_PRE_JUMP` redirects WAN1-marked (`0x1a0000`) port-53 queries to `:20201`.
- **Upstream DNS (both `main` and `eth8`):** Static **`1.1.1.1`** (Cloudflare) and **`8.8.8.8`** (Google), queried with `all-servers`. ISP DHCP nameservers (`192.168.0.1`, `205.171.2.65`) are explicitly disabled.
- **Local resolution:** `domain-needed`, `bogus-priv`, `localise-queries`, `cache-size=10000`, plus local `host-record` entries (for example `*.cam.vnot` on `10.0.20.0/24`). Integration API `dns/policies` is empty (0 records).

## Firewall & NAT

See `docs/firewall.md` for full Zone-Based Firewall zones, inter-VLAN segmentation rules, Torrent VPN kill-switch, and WAN1 port forwards.

## Overlay Network (Tailscale)

- Hosts may also run Tailscale (`tailscale0`, `100.64.0.0/10` + `fd7a:115c:a1e0::/48`, MagicDNS `100.100.100.100`).
- Tailscale search domains include local VLAN domains (`vnot`, `vadmin`) alongside the tailnet and personal domain.
