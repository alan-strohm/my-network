# Read-only helpers for the local UniFi Network Integration API v1.

# Default local UDM-SE Integration API v1 base URL
const DEFAULT_BASE_URL = "https://10.0.1.1/proxy/network/integration/v1"
# Default passage entry storing the read-only UniFi API key
const DEFAULT_PASSAGE_KEY = "unifi/api-readonly-key"
# Default passage executable (replaced with a Nix store path when packaged)
const DEFAULT_PASSAGE_BIN = "passage"

# Resolve the UniFi API key from $env.UNIFI_API_KEY (unless overridden) or passage.
def resolve-api-key [
  passage_key?: string # Optional passage entry name override
]: nothing -> string {
  # Honor UNIFI_API_KEY when set and --key-name was not explicitly passed
  if $passage_key == null {
    let env_key = ($env.UNIFI_API_KEY? | default "" | str trim)
    if ($env_key | is-not-empty) {
      return $env_key
    }
  }

  # Read the first line from passage so trailing metadata lines are ignored
  let entry = ($passage_key | default $DEFAULT_PASSAGE_KEY)
  let raw = (run-external $DEFAULT_PASSAGE_BIN "show" $entry)
  let key_lines = ($raw | lines)
  let key = if ($key_lines | is-empty) { "" } else { $key_lines.0 | str trim }
  if ($key | is-empty) {
    error make {
      msg: $"Empty API key returned by `passage show ($entry)`"
    }
  }
  $key
}

# Perform a read-only GET against the local UniFi Network Integration API v1.
#
# Examples:
#   unifi api-get /sites
#   unifi api-get /sites/<siteId>/devices?limit=100
export def api-get [
  path: string # API path relative to the UniFi Integration API v1 base URL (e.g. "/sites")
  --key-name (-k): string # Passage entry name for the API key (default: "unifi/api-readonly-key")
  --base-url (-b): string # Override UniFi API base URL (default: $env.UNIFI_BASE_URL or UDM-SE Admin IP)
]: nothing -> any {
  # Resolve the API key from the environment or passage
  let api_key = if $key_name == null {
    resolve-api-key
  } else {
    resolve-api-key $key_name
  }

  # Resolve the base URL from --base-url, $env.UNIFI_BASE_URL, or the UDM-SE default
  let env_base = ($env.UNIFI_BASE_URL? | default "" | str trim)
  let resolved_base = (
    if $base_url != null {
      $base_url
    } else if ($env_base | is-not-empty) {
      $env_base
    } else {
      $DEFAULT_BASE_URL
    }
    | str trim --right --char '/'
  )

  # Ensure the API path starts with a leading slash before joining
  let normalized_path = if ($path | str starts-with "/") { $path } else { $"/($path)" }
  let url = $"($resolved_base)($normalized_path)"

  # Issue a read-only GET against the local UDM-SE (self-signed cert) and return parsed JSON
  http get --insecure --headers {
    Accept: "application/json"
    "X-API-Key": $api_key
  } $url
}
