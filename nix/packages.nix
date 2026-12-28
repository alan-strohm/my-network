{ pkgs, repoRoot }:
let
  inherit (pkgs) lib;

  # Package the Nushell module and CLI entrypoint with pkgs.passage baked in
  unifiNuDir = pkgs.runCommand "my-network-nu-lib" { } ''
    mkdir -p "$out"
    substitute ${repoRoot + "/nu/unifi.nu"} "$out/unifi.nu" \
      --replace-fail 'const DEFAULT_PASSAGE_BIN = "passage"' \
                     'const DEFAULT_PASSAGE_BIN = "${lib.getExe pkgs.passage}"'
    cp ${repoRoot + "/nu/unifi-api-get.nu"} "$out/unifi-api-get"
  '';

  unifiNu = "${unifiNuDir}/unifi.nu";

  # POSIX-friendly CLI wrapper around `unifi api-get` that prints JSON
  unifi-api-get = pkgs.writeShellApplication {
    name = "unifi-api-get";
    text = ''
      exec "${lib.getExe pkgs.nushell}" --no-config-file --plugins '[]' "${unifiNuDir}/unifi-api-get" "$@"
    '';
  };

  # Interactive Nushell wrapper with the `unifi` module autoloaded via XDG_DATA_DIRS
  nu = pkgs.runCommand "my-network-nu" {
    nativeBuildInputs = [ pkgs.makeWrapper ];
    meta.mainProgram = "nu";
  } ''
    mkdir -p "$out/bin" "$out/share/nushell/vendor/autoload"
    printf 'use "%s"\n' "${unifiNu}" > "$out/share/nushell/vendor/autoload/my-network.nu"
    makeWrapper "${lib.getExe pkgs.nushell}" "$out/bin/nu" \
      --prefix XDG_DATA_DIRS : "$out/share" \
      --suffix XDG_DATA_DIRS : "/usr/local/share:/usr/share"
  '';

  # Default package providing both the wrapped `nu` shell and `unifi-api-get` CLI
  default = pkgs.symlinkJoin {
    name = "my-network-tools";
    paths = [
      unifi-api-get
      nu
    ];
    meta.mainProgram = "nu";
  };
in
{
  inherit
    default
    nu
    unifi-api-get
    unifiNu
    ;
}
