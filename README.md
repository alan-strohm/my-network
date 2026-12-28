# my-network

CLI assumption verification and architecture documentation for a home network built around a UniFi Dream Machine SE (`UDM-SE`).

## Goals & Documentation Philosophy

- **Architecture over inventory:** Document the network's structure, routing, VLANs, DNS, Wi-Fi roles, and firewall policies in general terms rather than inventorying individual client devices.
- **Exact where structure matters:** Record exact VLAN IDs, subnet CIDR ranges, DHCP ranges, upstream DNS, routing tables, and firewall/NAT policies.
- **Pragmatic naming:** Keep personal details light where reasonable (for example `<Site>` for Wi-Fi SSID prefixes like `<Site>NoT`, `<Site>Admin`, `<Site>2G`, `<Site>NoT2G`) without over-parameterizing short names like `vadmin` and `vnot`.
- **Official interfaces & durable checks:** Use standard Linux CLI tools over SSH for OS/routing checks and the official local UniFi Network Integration API v1 for UniFi application configuration.

## Usage (NixOS)

`scripts/netcheck.sh` loads its dependencies via a Nix shebang (`#!/usr/bin/env nix`), runs local Admin LAN checks, streams `scripts/router-check.sh` to the UDM-SE over SSH, and runs `scripts/unifi-api.sh` when `UNIFI_API_KEY` is set in your environment:

```bash
UNIFI_API_KEY=... ./scripts/netcheck.sh
```

Or export it in your shell session first:

```bash
export UNIFI_API_KEY=...
./scripts/netcheck.sh
```

### Creating a Read-Only UniFi Network API Key

UniFi API keys inherit the current role of the admin account that created them, and `View Only` admins cannot access the Integrations UI directly:

1. Create a dedicated local admin account in UniFi OS, temporarily give it permission to create an API key, and generate a key under **Settings → Control Plane → Integrations**.
2. Immediately downgrade that dedicated local account back to **View Only** and save.
3. `scripts/unifi-api.sh` automatically verifies on every run that `UNIFI_API_KEY` cannot write (by sending a harmless `DELETE` to a non-existent DNS policy UUID and asserting `HTTP 403`).

> **Note on `ping`:** `scripts/netcheck.sh` intentionally omits `nixpkgs#iputils` from `nix shell` so NixOS uses its setuid wrapper (`/run/wrappers/bin/ping`) instead of shadowing it with an unprivileged store binary.

## Nix / `home-manager` & Nushell Tools

### Flake Outputs

- `packages.<system>.nu` — Interactive Nushell with the `unifi` module autoloaded (`nix run <repo>#nu` or `nix shell <repo>#nu -c nu`).
- `packages.<system>.unifi-api-get` — POSIX CLI wrapper around `unifi api-get` that outputs JSON (`nix run <repo>#unifi-api-get -- /sites`).
- `packages.<system>.default` — Bundles `nu` and `unifi-api-get` (`nix shell <repo> -c nu`, `nix shell <repo> -c unifi-api-get /sites`).
- `homeManagerModules.default` — Installs `unifi-api-get` into `home.packages` and loads the `unifi` module into `programs.nushell` when `programs.my-network.enable = true;`.

### `home-manager` Integration

Add this repository as a flake input, include `inputs.my-network.homeManagerModules.default`, and enable `programs.my-network.enable = true;`:

```nix
inputs.my-network = {
  url = "git+ssh://git@github.com/alan-strohm/my-network.git";
  flake = true;
};
```

### `unifi api-get` / `unifi-api-get`

```nu
unifi api-get /sites
unifi api-get /sites/<siteId>/devices?limit=100
unifi api-get /sites --key-name unifi/other-key
```

- Reads the API key from `passage show unifi/api-readonly-key` by default (using `pkgs.passage` when packaged; override with `--key-name`/`-k`, or set `$env.UNIFI_API_KEY`).
- Targets `https://10.0.1.1/proxy/network/integration/v1` by default (override with `--base-url`/`-b` or `$env.UNIFI_BASE_URL`).

## Repository Layout

- `AGENTS.md` — Entry point for AI agents (documentation scope, safety rules, verified baseline).
- `flake.nix` / `nix/packages.nix` / `nix/home-manager.nix` — Flake packages (`default`, `nu`, `unifi-api-get`) and `home-manager` module (`programs.my-network.enable`).
- `nu/unifi.nu` / `nu/unifi-api-get.nu` — Read-only Nushell `unifi` module and POSIX JSON CLI entrypoint.
- `scripts/netcheck.sh` — Local NixOS entrypoint (local checks + SSH router check + official API check).
- `scripts/router-check.sh` — Read-only Linux/OS checks executed on the UDM-SE over SSH.
- `scripts/unifi-api.sh` — Read-only official UniFi Network Integration API v1 checks (including read-only key assertion).
- `docs/topology.md` — Gateway, UniFi backbone, VLANs, subnets, routing, and DNS.
- `docs/firewall.md` — Zone-Based Firewall zones, 3-tier segmentation, NoT no-internet model, VPN kill-switch, and port forwards.
- `docs/conventions.md` — VLAN numbering, addressing, DNS domain, and Wi-Fi SSID conventions.
- `docs/runbooks.md` — Practical CLI debugging and verification recipes for this network.
- `TODO.md` — Planned network improvements and open items requiring more research.
