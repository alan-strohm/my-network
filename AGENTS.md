# AGENTS.md — Home Network Guide

This repository documents a UniFi-based home network and provides read-only CLI scripts (`scripts/netcheck.sh`, `scripts/router-check.sh`, `scripts/unifi-api.sh`) and Nushell tools (`nu/unifi.nu`, `nu/unifi-api-get.nu`, exported via `flake.nix` / `nix/`) to verify documented assumptions and query the local UniFi API.

## Documentation Philosophy

- **Do not inventory individual client devices.** Focus on network architecture, UniFi backbone roles, VLANs, subnets, routing, DNS, Wi-Fi roles, and firewall/NAT policy.
- **Record exact structural values** for VLAN IDs, subnet CIDRs, gateway addresses, DHCP ranges, upstream DNS, routing tables, and firewall/NAT rules.
- **Pragmatic naming:** Use `<Site>` / `<site>` where clean (such as Wi-Fi SSID prefixes and the `Default` VLAN domain), while keeping short domain names like `vadmin` and `vnot` directly in the docs.

## Safety & Script Rules

- Keep all scripts and Nushell commands **read-only** and simple, with a one-line comment explaining each command.
- Pass `UNIFI_API_KEY` via environment variable or read on demand from `passage` (default `unifi/api-readonly-key` in `nu/unifi.nu`, pinned to `pkgs.passage` when packaged; never commit secrets or auto-load `.env` files); `scripts/unifi-api.sh` asserts on every run that the key is read-only (`HTTP 403` on a harmless `DELETE` of a non-existent UUID).
- On NixOS, declare local script dependencies via `#!/usr/bin/env nix` and `#! nix shell nixpkgs#<pkg> ... --command bash` (leave out `iputils` so `/run/wrappers/bin/ping` is used), and export reusable tools via `packages.<system>.{default,nu,unifi-api-get}` and `homeManagerModules.default` (`programs.my-network.enable`).

## Verified Baseline

- **Gateway:** UniFi Dream Machine SE (`UDM-SE`), UniFi OS `6.0.19` (`unifi-core 6.0.132`, Debian 13 Trixie), UniFi Network `11.1.61` (`unifi-native 11.1.61-38169-1`)
- **UniFi Infrastructure (7 adopted devices, all ONLINE on `Admin` `10.0.1.0/24`):**
  - 1× Gateway (`UDM-SE`), 2× PoE switches (`US 24 PoE 250W`, `USW Ultra 60W`), 4× Access Points (`1× U7 Pro`, `2× AC Pro`, `1× AC IW`)
- **WAN & Policy Routing:**
  - `eth8` (2.5GbE WAN1) UP at `192.168.0.7/24`, default route via `192.168.0.1` in policy table `201.eth8` (behind ISP router/modem)
  - `eth9` (WAN2 SFP+, table `202.eth9`) and `eth10` (LAN SFP+) DOWN
- **VLANs & Subnets (IPv4-only; IPv6 link-local only):**
  - VLAN `1` (`br0` / `Admin`, `GATEWAY`, `Internal` zone, mDNS ON): `10.0.1.0/24`, gw/DNS `10.0.1.1`, DHCP `.6`–`.254`, domain `vadmin`
  - VLAN `10` (`br10` / `Default`, `GATEWAY`, `Internal` zone, mDNS ON): `10.0.10.0/24`, gw/DNS `10.0.10.1`, DHCP `.6`–`.254`, domain `<site>`
  - VLAN `20` (`br20` / `NoT`, `GATEWAY`, `Internal` zone, mDNS OFF): `10.0.20.0/24`, gw/DNS `10.0.20.1`, DHCP `.6`–`.254`, domain `vnot`
  - VLAN `30` (`br30` / `WAN-Transit`, `UNMANAGED` L2-only): carries upstream WAN transit across UniFi switches
- **Wi-Fi (5 SSIDs):** `<Site>` (5/6 GHz, WPA2/WPA3, `Default`), `<Site>2G` (2.4 GHz, WPA2, `Default`), `<Site>Admin` (2.4/5/6 GHz, WPA2/WPA3, `Admin`), `<Site>NoT` (5 GHz, WPA2, `NoT`), `<Site>NoT2G` (2.4 GHz, WPA2, `NoT`)
- **DNS:** Two `bind-to-device` `dnsmasq` instances (`dnsmasq-main` on `:53`, `dnsmasq-eth8` on `:20201`), static upstreams `1.1.1.1` & `8.8.8.8` (ISP DHCP DNS disabled), `*.cam.vnot` local host-records on VLAN 20
- **Firewall & NAT:** Zone-Based Firewall (`iptables` backend). `Admin` > `Default` (internet allowed, other VLANs blocked except allowed services) > `NoT` (**no internet** and no other VLANs except NTP `123` and Home Assistant `1883`/`8883`/`5683`); Torrent host (`10.0.1.10`) VPN kill-switch (`PIA IPs` + WireGuard `1337`); inbound Tailscale `41641/udp` and 2 WAN1 port forwards (`:8047 → 10.0.1.7:32400`, `:53722 → 10.0.1.10:53722`)
- **Overlay:** Tailscale (`100.64.0.0/10`, MagicDNS `100.100.100.100`) used on hosts with local VLAN search domains (`vnot`, `vadmin`)

## Documentation Map

- `docs/topology.md` — Gateway, UniFi backbone, VLANs, subnets, routing, and DNS.
- `docs/firewall.md` — Zone-Based Firewall zones, 3-tier segmentation, NoT isolation, VPN kill-switch, and NAT/port-forwards.
- `docs/conventions.md` — Addressing, domain, and Wi-Fi SSID conventions.
- `docs/runbooks.md` — Step-by-step CLI diagnostics for common issues.
- `TODO.md` — Planned network improvements and open items requiring more research.
