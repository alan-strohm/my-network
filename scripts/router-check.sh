#!/usr/bin/env bash
# Runs on the UDM-SE over SSH (read-only): OS, VLAN, routing, DNS, and firewall assumption checks

# Optional exact Default VLAN domain passed from netcheck.sh (empty if unset)
SITE_DOMAIN="${1:-}"
# Track failed router-side checks so SSH returns non-zero on drift
REMOTE_FAILURES=0

# Helper function: run a check quietly and report PASS or FAIL
check() {
  local label="$1"
  shift
  if "$@" >/dev/null 2>&1; then
    echo "PASS: $label"
  else
    echo "FAIL: $label"
    REMOTE_FAILURES=$((REMOTE_FAILURES + 1))
  fi
}

echo "--- Router Checks: Hardware, OS, VLANs, DHCP & IPv4-Only ---"
# Read device summary, OS release, interface addresses, and dnsmasq DHCP configs once
DEV_INFO=$(ubnt-device-info summary 2>/dev/null || true)
OS_RELEASE=$(cat /etc/os-release 2>/dev/null || true)
IF_ADDRS=$(ip -br addr)
DHCP_CONF=$(cat /run/dnsmasq.dhcp.conf.d/*.conf 2>/dev/null || true)

# Verify the gateway hardware model is still UDM-SE
check "Gateway model is UDM-SE" grep -q 'UDM-SE' <<<"$DEV_INFO"
# Verify the UDM-SE base OS is Debian 11 (bullseye)
check "Base OS is Debian 11 (bullseye)" grep -q 'bullseye' <<<"$OS_RELEASE"
# Verify WAN1 (eth8) is UP with an IP in 192.168.0.0/24
check "WAN1 (eth8) is UP in 192.168.0.0/24" grep -Eq '^eth8[[:space:]]+UP[[:space:]]+192\.168\.0\.[0-9]+/24' <<<"$IF_ADDRS"
# Verify Admin VLAN 1 bridge (br0) has gateway IP 10.0.1.1/24
check "VLAN 1 / Admin (br0) is 10.0.1.1/24" grep -Eq '^br0[[:space:]]+UP[[:space:]]+10\.0\.1\.1/24' <<<"$IF_ADDRS"
# Verify Default VLAN 10 bridge (br10) has gateway IP 10.0.10.1/24
check "VLAN 10 / Default (br10) is 10.0.10.1/24" grep -Eq '^br10[[:space:]]+UP[[:space:]]+10\.0\.10\.1/24' <<<"$IF_ADDRS"
# Verify NoT VLAN 20 bridge (br20) has gateway IP 10.0.20.1/24
check "VLAN 20 / NoT (br20) is 10.0.20.1/24" grep -Eq '^br20[[:space:]]+UP[[:space:]]+10\.0\.20\.1/24' <<<"$IF_ADDRS"
# Verify VLAN 30 / WAN-Transit bridge (br30) is UP
check "VLAN 30 / WAN-Transit (br30) bridge is UP" grep -Eq '^br30[[:space:]]+UP' <<<"$IF_ADDRS"

# Verify DHCP pool (.6-.254) and local domain for br0 (Admin)
check "br0 DHCP pool is 10.0.1.6-254" grep -q 'dhcp-range=.*,10\.0\.1\.6,10\.0\.1\.254,' <<<"$DHCP_CONF"
check "br0 local DNS domain is vadmin" grep -q '^domain=vadmin,br0$' <<<"$DHCP_CONF"
# Verify DHCP pool (.6-.254) and local domain for br10 (Default)
check "br10 DHCP pool is 10.0.10.6-254" grep -q 'dhcp-range=.*,10\.0\.10\.6,10\.0\.10\.254,' <<<"$DHCP_CONF"
if [ -n "$SITE_DOMAIN" ]; then
  # Verify br10 local domain matches SITE_DOMAIN when provided
  check "br10 domain matches SITE_DOMAIN ($SITE_DOMAIN)" grep -q "^domain=${SITE_DOMAIN},br10$" <<<"$DHCP_CONF"
else
  # Verify br10 has a local DNS domain configured
  check "br10 has a local DNS domain configured" grep -Eq '^domain=[^,]+,br10$' <<<"$DHCP_CONF"
fi
# Verify DHCP pool (.6-.254) and local domain for br20 (NoT)
check "br20 DHCP pool is 10.0.20.6-254" grep -q 'dhcp-range=.*,10\.0\.20\.6,10\.0\.20\.254,' <<<"$DHCP_CONF"
check "br20 local DNS domain is vnot" grep -q '^domain=vnot,br20$' <<<"$DHCP_CONF"

# Verify IPv6 remains disabled (no default IPv6 route)
check "IPv6 has no default route (IPv4-only)" bash -c '! ip -6 route | grep -q "^default "'

echo ""
echo "--- Router Checks: WAN Routing, DNS & Zone Firewall Chains ---"
# Read WAN1 policy routing table, listening sockets, upstream resolv files, and iptables chains once
WAN1_ROUTE=$(ip route show table 201 2>/dev/null || true)
LISTEN_SOCKS=$(ss -tlunp 2>/dev/null || true)
UPSTREAM_MAIN=$(cat /run/resolv.conf.d/main 2>/dev/null || true)
UPSTREAM_ETH8=$(cat /run/resolv.conf.d/eth8 2>/dev/null || true)
IPT_CHAINS=$(iptables -S | awk '/^-N UBIOS_/ {print $2}')

# Verify WAN1 policy table 201 routes default traffic via 192.168.0.1 on eth8
check "WAN1 table 201 default route is via 192.168.0.1 dev eth8" grep -q '^default via 192\.168\.0\.1 dev eth8 ' <<<"$WAN1_ROUTE"
# Verify main dnsmasq instance is listening on port 53 (bind-to-device)
check "dnsmasq-main is listening on :53" grep -q ':53[[:space:]].*"dnsmasq"' <<<"$LISTEN_SOCKS"
# Verify eth8 PBR dnsmasq instance is listening on port 20201
check "dnsmasq-eth8 is listening on :20201" grep -q ':20201[[:space:]].*"dnsmasq"' <<<"$LISTEN_SOCKS"
# Verify static upstream DNS servers (1.1.1.1 and 8.8.8.8) are active for main and eth8
check "Upstream DNS (main) uses 1.1.1.1" grep -qx 'nameserver 1.1.1.1' <<<"$UPSTREAM_MAIN"
check "Upstream DNS (main) uses 8.8.8.8" grep -qx 'nameserver 8.8.8.8' <<<"$UPSTREAM_MAIN"
check "Upstream DNS (eth8) uses 1.1.1.1" grep -qx 'nameserver 1.1.1.1' <<<"$UPSTREAM_ETH8"
check "Upstream DNS (eth8) uses 8.8.8.8" grep -qx 'nameserver 8.8.8.8' <<<"$UPSTREAM_ETH8"
# Verify Zone-Based Firewall chains exist in iptables
check "Zone firewall chain UBIOS_LAN_LAN_USER is present" grep -qx 'UBIOS_LAN_LAN_USER' <<<"$IPT_CHAINS"
check "Zone firewall chain UBIOS_LAN_WAN_USER is present" grep -qx 'UBIOS_LAN_WAN_USER' <<<"$IPT_CHAINS"
check "Zone firewall chain UBIOS_WAN_LAN_USER is present" grep -qx 'UBIOS_WAN_LAN_USER' <<<"$IPT_CHAINS"

# Exit with the number of failed router-side checks (0 = all passed)
exit "$REMOTE_FAILURES"
