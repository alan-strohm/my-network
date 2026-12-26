{ repoRoot }:
{ config, lib, ... }:
{
  programs.nushell.extraConfig = lib.mkIf config.programs.nushell.enable ''
    use "${repoRoot}/nu/unifi.nu"
  '';
}
