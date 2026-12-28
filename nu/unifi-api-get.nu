#!/usr/bin/env nu
# POSIX-friendly CLI wrapper around `unifi api-get` that prints JSON.

use ./unifi.nu

# Perform a read-only GET against the local UniFi Network Integration API v1 and print JSON.
def main [
  path: string # API path relative to the UniFi Integration API v1 base URL (e.g. "/sites")
  --key-name (-k): string # Passage entry name for the API key (default: "unifi/api-readonly-key")
  --base-url (-b): string # Override UniFi API base URL (default: $env.UNIFI_BASE_URL or UDM-SE Admin IP)
] {
  # Forward optional flags cleanly to the shared `unifi api-get` implementation
  let result = if $key_name != null and $base_url != null {
    unifi api-get $path --key-name $key_name --base-url $base_url
  } else if $key_name != null {
    unifi api-get $path --key-name $key_name
  } else if $base_url != null {
    unifi api-get $path --base-url $base_url
  } else {
    unifi api-get $path
  }

  # Serialize the structured Nushell output back to JSON for POSIX pipelines
  $result | to json
}
