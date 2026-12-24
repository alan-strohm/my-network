# Network Improvement TODO

Tracked architectural improvements and open questions identified during discovery. Update `docs/` and `scripts/` assumption checks after completing each item.

## Planned Improvements

- [ ] **Clean up Zone-Based Firewall migration leftovers**
  - UniFi Network 11's automatic legacy-to-zone migration duplicated the 17 `LAN_IN` rules across `Internal → External`, `Internal → Vpn`, and `Internal → Hotspot` (with mismatched enabled states on disabled rules) and created paired `[10000] ALLOW` + `[10001] BLOCK` rules both named `Allow Tailscale` across `External → Internal`/`External`/`Vpn`/`Hotspot`.
  - Also audit and prune stale objects: disabled camera rules, the unreferenced `Aqara` Traffic Matching List, legacy `Time Machine` AFP port `548` (macOS moved to SMB `445`), and whether the `:53722` WAN port forward into `10.0.1.10` (`Torrent`) is still needed given the VPN kill-switch.

- [ ] **Switch UDM-SE SSH from password to SSH keys**
  - Add SSH public-key auth for `root@10.0.1.1` (and consider disabling SSH password authentication in UniFi OS Console settings). Hardens management access and lets `./scripts/netcheck.sh` run unattended without a password prompt.

- [ ] **Move `Default` and `NoT` into separate Firewall Zones**
  - Currently `Admin`, `Default`, and `NoT` all sit in the single `Internal` zone using legacy workarounds (`All local addresses`, 4-CIDR `All IP Addresses`, and a manual `Allow all Established and Related Sessions` rule).
  - Putting `Default` and `NoT` into dedicated zones aligns with modern UniFi Zone-Based defaults: native `Allow Return Traffic`, cleaner zone-to-zone isolation (which won't silently drift if a new VLAN is added), and blocking `NoT` internet via `NoT → External` or the network-level `Allow Internet Access` toggle. Best done incrementally after cleaning up migration duplicates.

- [ ] **Eliminate Double NAT on WAN1 (`192.168.0.7/24` behind ISP gateway `192.168.0.1`)**
  - `eth8` currently sits behind an upstream ISP router (CenturyLink/Quantum, based on disabled DHCP DNS `205.171.2.65`), which adds a second NAT/DHCP layer and makes UDM-SE port forwards (`8047`, `53722`) and Tailscale (`41641/udp`) depend on upstream forwarding/DMZ and `192.168.0.7` staying stable.
  - Put the ISP modem/ONT into Transparent Bridge Mode (configuring WAN VLAN tagging on the UDM-SE if required, while accounting for `WAN-Transit` VLAN 30). Expect a brief internet outage during cutover.

## Needs More Research

- [ ] **Servers / DMZ VLAN segmentation model**
  - Internet-exposed and shared hosts (such as Plex `10.0.1.7`, Home Assistant `10.0.1.6`, and Torrent `10.0.1.10`) currently live on `Admin` (`10.0.1.0/24`) alongside UDM-SE, switch, and AP management.
  - Research whether the security benefit of moving servers into a separate `Servers`/`DMZ` VLAN outweighs the complexity of re-addressing hosts, updating Docker/DNS/port-forwards, and maintaining extra inter-VLAN rules.

- [ ] **Combining Wi-Fi SSIDs (consolidating `*2G` / `*NoT2G`)**
  - The network currently broadcasts 5 SSIDs (`<Site>`, `<Site>2G`, `<Site>Admin`, `<Site>NoT`, `<Site>NoT2G`) — an older pattern that adds beacon overhead and leaves `<Site>` without a 2.4 GHz fallback at range edges.
  - Research compatibility of existing IoT devices and older Wi-Fi 5 APs (`AC Pro`, `AC IW`) with combined-band SSIDs, WPA2/WPA3 transition mode, and UniFi's `IoT Optimized` broadcast type before taking on the churn of re-joining devices.
