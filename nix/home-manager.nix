{ repoRoot }:
{ config, lib, pkgs, ... }:
let
  cfg = config.programs.my-network;
  myPackages = import ./packages.nix { inherit pkgs repoRoot; };
in
{
  options.programs.my-network = {
    enable = lib.mkEnableOption "my-network CLI and Nushell tools";
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ myPackages.unifi-api-get ];

    programs.nushell.extraConfig = lib.mkIf config.programs.nushell.enable ''
      use "${myPackages.unifiNu}"
    '';
  };
}
