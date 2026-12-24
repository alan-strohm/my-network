#!/usr/bin/env bash
# Read-only assumption checks via the official local UniFi Network Integration API v1
# Requires UNIFI_API_KEY in the environment; uses curl and jq.

UNIFI_BASE_URL="${UNIFI_BASE_URL:-https://10.0.1.1/proxy/network/integration/v1}"
# Track failed API assumption checks so the script exits non-zero on drift
API_FAILURES=0

# Helper function: run a check command quietly and report PASS or FAIL
check() {
  local label="$1"
  shift
  if "$@" >/dev/null 2>&1; then
    echo "PASS: $label"
  else
    echo "FAIL: $label"
    API_FAILURES=$((API_FAILURES + 1))
  fi
}

# Helper function: perform a read-only GET against the local UniFi Integration API
api_get() {
  local path="$1"
  curl -skf -H "Accept: application/json" -H "X-API-Key: $UNIFI_API_KEY" "${UNIFI_BASE_URL}${path}"
}

echo "--- API Checks: Key Safety, Site, VLANs, UniFi Gear, Wi-Fi & Firewall ---"
# Fetch local sites once and extract the primary siteId
SITES_JSON=$(api_get "/sites" || true)
SITE_ID=$(jq -r '.data[0].id // empty' <<<"$SITES_JSON" 2>/dev/null || true)
# Verify we can read the Default site from the official Integration API
check "Integration API returns site Default" test -n "$SITE_ID"

if [ -z "$SITE_ID" ]; then
  echo "Could not determine siteId from /sites; stopping API checks." >&2
  exit 1
fi

# Probe write access safely by attempting to DELETE a non-existent DNS policy UUID (zero mutation risk)
WRITE_STATUS=$(curl -sk -o /dev/null -w '%{http_code}' -X DELETE \
  -H "Accept: application/json" \
  -H "X-API-Key: $UNIFI_API_KEY" \
  "${UNIFI_BASE_URL}/sites/${SITE_ID}/dns/policies/00000000-0000-0000-0000-000000000000" || true)
# Verify the API key is read-only (View Only returns HTTP 403; a writable key would return 404/400/2xx)
check "UNIFI_API_KEY is read-only (harmless DELETE returned HTTP 403; got: ${WRITE_STATUS:-none})" test "$WRITE_STATUS" = "403"

# Fetch networks, adopted devices, Wi-Fi broadcasts, firewall zones, matching lists, and policies once
NETS_JSON=$(api_get "/sites/${SITE_ID}/networks?limit=100" || true)
DEVS_JSON=$(api_get "/sites/${SITE_ID}/devices?limit=100" || true)
WIFI_JSON=$(api_get "/sites/${SITE_ID}/wifi/broadcasts?limit=100" || true)
ZONES_JSON=$(api_get "/sites/${SITE_ID}/firewall/zones?limit=100" || true)
TML_JSON=$(api_get "/sites/${SITE_ID}/traffic-matching-lists?limit=100" || true)
POL_JSON=$(api_get "/sites/${SITE_ID}/firewall/policies?limit=100" || true)

# Verify the 4 expected UniFi networks (VLANs 1, 10, 20, 30) and their management modes
check "Network Admin exists on VLAN 1 (GATEWAY)" jq -e '.data[] | select(.name=="Admin" and .vlanId==1 and .management=="GATEWAY")' <<<"$NETS_JSON"
check "Network Default exists on VLAN 10 (GATEWAY)" jq -e '.data[] | select(.name=="Default" and .vlanId==10 and .management=="GATEWAY")' <<<"$NETS_JSON"
check "Network NoT exists on VLAN 20 (GATEWAY)" jq -e '.data[] | select(.name=="NoT" and .vlanId==20 and .management=="GATEWAY")' <<<"$NETS_JSON"
check "Network WAN-Transit exists on VLAN 30 (UNMANAGED)" jq -e '.data[] | select(.name=="WAN-Transit" and .vlanId==30 and .management=="UNMANAGED")' <<<"$NETS_JSON"

# Verify all 7 adopted UniFi infrastructure devices are ONLINE
check "7 adopted UniFi infrastructure devices are ONLINE" jq -e '(.data | length) == 7 and all(.data[]; .state == "ONLINE")' <<<"$DEVS_JSON"

# Verify the 5 enabled Wi-Fi broadcasts match the expected suffix/band/security architecture
check "5 enabled Wi-Fi SSIDs are present" jq -e '[.data[] | select(.enabled==true)] | length == 5' <<<"$WIFI_JSON"
check "Admin SSID (*Admin) uses NATIVE VLAN on 2.4/5/6 GHz" jq -e '.data[] | select((.name | endswith("Admin")) and .network.type=="NATIVE" and (.broadcastingFrequenciesGHz | sort == [2.4,5,6]))' <<<"$WIFI_JSON"
check "NoT 5G SSID (*NoT) is on 5 GHz (WPA2)" jq -e '.data[] | select((.name | endswith("NoT")) and .broadcastingFrequenciesGHz==[5] and .securityConfiguration.type=="WPA2_PERSONAL")' <<<"$WIFI_JSON"
check "NoT 2.4G SSID (*NoT2G) is on 2.4 GHz (WPA2)" jq -e '.data[] | select((.name | endswith("NoT2G")) and .broadcastingFrequenciesGHz==[2.4] and .securityConfiguration.type=="WPA2_PERSONAL")' <<<"$WIFI_JSON"
check "Default 2.4G SSID (*2G, not *NoT2G) is on 2.4 GHz (WPA2)" jq -e '.data[] | select((.name | endswith("2G")) and (.name | endswith("NoT2G") | not) and .broadcastingFrequenciesGHz==[2.4] and .securityConfiguration.type=="WPA2_PERSONAL")' <<<"$WIFI_JSON"
check "Primary Default SSID is on 5/6 GHz (WPA2/WPA3)" jq -e '.data[] | select((.broadcastingFrequenciesGHz | sort == [5,6]) and .securityConfiguration.type=="WPA2_WPA3_PERSONAL")' <<<"$WIFI_JSON"

# Verify the Internal firewall zone contains all 3 L3 VLANs
check "Internal firewall zone contains 3 networks (Admin, Default, NoT)" jq -e '.data[] | select(.name=="Internal" and (.networkIds | length) == 3)' <<<"$ZONES_JSON"
# Verify core Traffic Matching Lists used for segmentation still match the 3 VLAN subnets and all-IPv4 block
check "Matching list 'All local addresses' covers 10.0.1/10/20.0/24" jq -e '.data[] | select(.name=="All local addresses" and ([.items[].value] | sort == ["10.0.1.0/24","10.0.10.0/24","10.0.20.0/24"]))' <<<"$TML_JSON"
check "Matching list 'All IP Addresses' covers all IPv4 space" jq -e '.data[] | select(.name=="All IP Addresses" and ([.items[].value] | sort == ["0.0.0.0/1","128.0.0.0/2","192.0.0.0/3","224.0.0.0/4"]))' <<<"$TML_JSON"
# Verify key segmentation deny rules remain enabled
check "Firewall policy 'Block all NoT' is enabled (BLOCK)" jq -e '[.data[] | select(.name=="Block all NoT" and .enabled==true and .action.type=="BLOCK")] | length >= 1' <<<"$POL_JSON"
check "Firewall policy 'Block default to LAN' is enabled (BLOCK)" jq -e '[.data[] | select(.name=="Block default to LAN" and .enabled==true and .action.type=="BLOCK")] | length >= 1' <<<"$POL_JSON"
check "Firewall policy 'Block Torrent' is enabled (BLOCK)" jq -e '[.data[] | select(.name=="Block Torrent" and .enabled==true and .action.type=="BLOCK")] | length >= 1' <<<"$POL_JSON"

# Exit with the number of failed API checks (0 = all passed)
exit "$API_FAILURES"
