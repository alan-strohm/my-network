# Firewall, Segmentation & NAT Policy

This network runs UniFi's **Zone-Based Firewall** (migrated automatically in UniFi Network `11.1.61`, backed by `iptables` `UBIOS_<SRC>_<DST>_USER` chains).

## Zone Layout

| Zone | Attached Networks / Interfaces |
| --- | --- |
| `Internal` | `Admin` (VLAN 1, `10.0.1.0/24`), `Default` (VLAN 10, `10.0.10.0/24`), `NoT` (VLAN 20, `10.0.20.0/24`) |
| `External` | WAN1 (`eth8`), WAN2 (`eth9`) |
| `Gateway` | UDM-SE local services |
| `Dmz`, `Hotspot`, `Vpn` | Built-in system zones (no local VLANs attached) |

> **Migration note:** Because rules were migrated from legacy `LAN_IN` / `WAN_IN`, all three L3 VLANs currently share the single `Internal` zone, and the migrated inter-VLAN rule set is duplicated across `Internal → Internal`, `Internal → External`, `Internal → Vpn`, and `Internal → Hotspot`.

## Trust Tiers & Inter-VLAN Segmentation

The firewall implements a 3-tier trust hierarchy plus a VPN kill-switch pattern, ordered from baseline allows → selective exceptions → broad deny rules:

1. **Global baseline allows (all internal subnets `10.0.1.0/24`, `10.0.10.0/24`, `10.0.20.0/24`):**
   - `Allow all Established and Related Sessions` (stateful return traffic)
   - `Allow all NTP Requests` (port `123`)
2. **`Admin` (`10.0.1.0/24`) — Highest trust:**
   - Can initiate connections to `Default`, `NoT`, and the internet.
   - **Exception — Torrent VPN kill-switch (`10.0.1.10`):** Blocked from `All IP Addresses` (`0.0.0.0/1`, `128.0.0.0/2`, `192.0.0.0/3`, `224.0.0.0/4`) except to PIA VPN endpoint IPs and WireGuard port `1337`.
3. **`Default` (`10.0.10.0/24`) — User LAN (internet allowed, other VLANs blocked):**
   - `Block default to LAN` blocks new connections from `Default` to `All local addresses` (`10.0.1.0/24`, `10.0.10.0/24`, `10.0.20.0/24`), while still permitting internet egress.
   - **Selective allow exceptions before the block:**
     - **Admin Services** (`10.0.1.5`–`10.0.1.7`): ports `80`, `443`, `8123` (Home Assistant), `32400` (Plex), `52380`, `1883`/`8883` (MQTT/MQTTS), `5683` (CoAP).
     - **Discovery / mDNS:** `224.0.0.251` on ports `5353` (mDNS), `3702` (WS-Discovery), `1900` (SSDP), `161` (SNMP).
     - **Media & Casting:** Chromecasts (`8008`, `8009`, `5556`, `5558`, `5353`, `1900`, `32768`–`61000`) and media player (`Shield`) access.
     - **Backups & Printing:** Macs → Admin servers on port `548` (Time Machine / AFP), and LAN access to the Printer.
4. **`NoT` (`10.0.20.0/24`) — Network of Things (NO internet, NO other VLANs):**
   - `Block all NoT` blocks new connections from `NoT` to `All IP Addresses` (both local VLANs **and** the internet — "Network of Things" rather than Internet of Things).
   - **Selective allow exceptions before the block:**
     - **NTP:** port `123` (via global NTP rule).
     - **Home Assistant** (`10.0.1.6`): ports `1883` (MQTT), `8883` (MQTTS), `5683` (CoAP).
     - **Chromecast outbound** (for designated cast devices on `Chromecast Ports`).

## Gateway Access (`Internal → Gateway`)

- Explicit `Allow mDNS` (in addition to system-defined DHCP/DNS/gateway management rules).

## Outbound NAT & Inbound WAN (`External → Internal`)

- **Outbound NAT:** `MASQUERADE` on `eth8` (WAN1) and `eth9` (WAN2).
- **Direct Tailscale traversal:** `External → Internal` allows UDP port `41641` (`Allow Tailscale`).
  - _Note:_ Migration left a second `BLOCK` rule also named `Allow Tailscale` immediately after the `ALLOW` rule (`index 10001`), plus duplicates for `External → External`/`Vpn`/`Hotspot`.
- **WAN1 Port Forwards (`eth8`, with hairpin `MASQUERADE` from `br0`):**
  - `eth8:8047` (TCP/UDP) → `10.0.1.7:32400` (Plex)
  - `eth8:53722` (TCP/UDP) → `10.0.1.10:53722` (Torrent)
