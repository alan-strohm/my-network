# Naming & Addressing Conventions

This file captures the network's addressing and naming patterns so the architecture is easy to understand without turning into a per-device inventory.

## VLAN Numbering & Addressing Convention

- **Subnet pattern:** `10.0.<VLAN_ID>.0/24`
  - `Admin` on native VLAN `1` → `10.0.1.0/24` (`br0`)
  - `Default` on VLAN `10` → `10.0.10.0/24` (`br10`)
  - `NoT` on VLAN `20` → `10.0.20.0/24` (`br20`)
  - `WAN-Transit` on VLAN `30` → L2-only (`br30`, `UNMANAGED`)
- **Gateway & DNS:** Always `.1` (`10.0.<VLAN_ID>.1`).
- **Static infrastructure gap:** `.2`–`.5` reserved below the DHCP pool.
- **DHCP pool:** Always `.6`–`.254` with an `86400`s (24-hour) lease time and ping conflict detection enabled.

## Local DNS Domains

- Each L3 VLAN has its own local DNS domain in UniFi (`v` in `vadmin`/`vnot` is the site's first initial):
  - VLAN `1` (`Admin`, `br0`): `vadmin`
  - VLAN `10` (`Default`, `br10`): `<site>`
  - VLAN `20` (`NoT`, `br20`): `vnot`
- **Sub-domain grouping:** Functional device classes can use sub-domains under their VLAN domain — for example, cameras on `NoT` (`10.0.20.0/24`) use `<name>.cam.vnot` local `host-record` entries.

## Wi-Fi SSID Patterns (5 SSIDs)

Using `<Site>` for the site prefix (verified via Integration API v1):

| Pattern | Role | Bands | Security | Associated VLAN / Domain |
| --- | --- | --- | --- | --- |
| `<Site>` | Primary LAN (modern clients) | 5 GHz, 6 GHz | WPA2/WPA3 Personal | VLAN `10` / `Default` (`<site>`) |
| `<Site>2G` | Primary LAN (2.4 GHz-only devices) | 2.4 GHz | WPA2 Personal | VLAN `10` / `Default` (`<site>`) |
| `<Site>Admin` | Admin / management | 2.4 GHz, 5 GHz, 6 GHz | WPA2/WPA3 Personal | VLAN `1` / `Admin` (`vadmin`, native) |
| `<Site>NoT` | Network of Things (5 GHz IoT) | 5 GHz | WPA2 Personal | VLAN `20` / `NoT` (`vnot`) |
| `<Site>NoT2G` | Network of Things (2.4 GHz IoT) | 2.4 GHz | WPA2 Personal | VLAN `20` / `NoT` (`vnot`) |

**Design pattern:** 2.4 GHz-only devices are separated onto dedicated `*2G` WPA2-Personal SSIDs for both `Default` and `NoT`, keeping the primary `<Site>` SSID on 5/6 GHz with WPA2/WPA3.
