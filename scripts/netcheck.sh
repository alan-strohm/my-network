#!/usr/bin/env nix
#! nix shell nixpkgs#bash nixpkgs#coreutils nixpkgs#gawk nixpkgs#gnugrep nixpkgs#iproute2 nixpkgs#openssh nixpkgs#curl nixpkgs#jq --command bash
# Local NixOS entrypoint: Phase 1 checks + UDM-SE SSH checks + official UniFi Integration API checks
# Set UNIFI_API_KEY in your environment to enable official UniFi API checks.

# Resolve this script's directory so helper scripts work from any working directory
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
# Track failed assumption checks so the script exits non-zero if anything drifted
FAILURES=0

# Helper function: run a check command quietly and report PASS or FAIL
check() {
  local label="$1"
  shift
  if "$@" >/dev/null 2>&1; then
    echo "PASS: $label"
  else
    echo "FAIL: $label"
    FAILURES=$((FAILURES + 1))
  fi
}

echo "=== Phase 1 Checks: Local Admin LAN & Gateway Baseline ==="
# Read the local IPv4 routing table once for the checks below
ROUTES=$(ip route)
# Extract the default gateway IP from the default route
GATEWAY_IP=$(awk '/^default / {print $3; exit}' <<<"$ROUTES")
# Extract the primary LAN interface name from the default route
LAN_IF=$(awk '/^default / {print $5; exit}' <<<"$ROUTES")

# Verify the default gateway is still 10.0.1.1 (Admin VLAN gateway)
check "Default gateway is 10.0.1.1 (got: ${GATEWAY_IP:-none})" test "$GATEWAY_IP" = "10.0.1.1"
# Verify the local host has a route for the 10.0.1.0/24 Admin subnet
check "10.0.1.0/24 Admin subnet route is present" grep -q '^10\.0\.1\.0/24 ' <<<"$ROUTES"
# Verify the gateway responds to ping using NixOS's setuid ping wrapper
check "Gateway 10.0.1.1 responds to ping" ping -c 1 -W 2 10.0.1.1

# Fetch the gateway SSH banner once for verification
SSH_BANNER=$(ssh-keyscan -T 2 10.0.1.1 2>&1 || true)
# Verify port 22 still serves Debian OpenSSH (UniFi OS)
check "Gateway 10.0.1.1:22 exposes Debian OpenSSH" grep -q 'OpenSSH.*Debian' <<<"$SSH_BANNER"

# Fetch the gateway HTTPS headers once for verification
HTTPS_HEADERS=$(curl -skI --max-time 3 "https://10.0.1.1/" 2>/dev/null || true)
# Verify port 443 still serves the UniFi nginx web UI
check "Gateway 10.0.1.1:443 serves UniFi nginx HTTPS" grep -qi '^server: nginx' <<<"$HTTPS_HEADERS"

# Check systemd-resolved LAN DNS settings when resolvectl is available
if command -v resolvectl >/dev/null && [ -n "${LAN_IF:-}" ]; then
  # Read the DNS servers assigned to the LAN interface
  LAN_DNS=$(resolvectl dns "$LAN_IF" 2>/dev/null || true)
  # Verify the LAN interface uses 10.0.1.1 for DNS
  check "LAN interface ($LAN_IF) DNS includes 10.0.1.1" grep -q '10\.0\.1\.1' <<<"$LAN_DNS"
  # Read the DNS search domains assigned to the LAN interface
  LAN_DOMAIN=$(resolvectl domain "$LAN_IF" 2>/dev/null || true)
  # Verify the LAN interface search domain includes vadmin
  check "LAN interface ($LAN_IF) search domain includes vadmin" grep -qw 'vadmin' <<<"$LAN_DOMAIN"
fi

echo ""
echo "=== Router Checks & Discovery: UDM-SE via SSH (Read-Only) ==="
# Default SSH target for UDM-SE; override with UNIFI_SSH_TARGET=user@host if needed
UNIFI_SSH_TARGET="${UNIFI_SSH_TARGET:-root@10.0.1.1}"
# Optional exact Default VLAN domain check (passed via SITE_DOMAIN env var)
SITE_DOMAIN="${SITE_DOMAIN:-}"

# Stream router-check.sh over a single SSH session so it needs no nested quoting
ssh "$UNIFI_SSH_TARGET" bash -s -- "$SITE_DOMAIN" < "$SCRIPT_DIR/router-check.sh"
SSH_RC=$?
if [ "$SSH_RC" -ne 0 ]; then
  # Add remote check failure count (or 255 on SSH connection error) to total failures
  FAILURES=$((FAILURES + SSH_RC))
fi

echo ""
echo "=== Official Local UniFi Network Integration API (Read-Only) ==="
if [ -n "${UNIFI_API_KEY:-}" ]; then
  # Run official UniFi API checks (including read-only key assertion) and Phase 5 discovery
  bash "$SCRIPT_DIR/unifi-api.sh"
  API_RC=$?
  if [ "$API_RC" -ne 0 ]; then
    FAILURES=$((FAILURES + API_RC))
  fi
else
  # Skip API checks cleanly when UNIFI_API_KEY is not set in the environment
  echo "SKIP: UNIFI_API_KEY is not set (export UNIFI_API_KEY=... to run official UniFi API checks)"
fi

echo ""
echo "=== Summary ==="
# Print total assumption failures and exit non-zero if any check failed
echo "Assumption failures: $FAILURES"
exit "$FAILURES"
