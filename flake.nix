{
  description = "Home network documentation and read-only CLI tools";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forAllSystems (
        pkgs:
        let
          myPackages = import ./nix/packages.nix {
            inherit pkgs;
            repoRoot = self;
          };
        in
        {
          inherit (myPackages) default nu unifi-api-get;
        }
      );

      homeManagerModules.default = import ./nix/home-manager.nix {
        repoRoot = self;
      };
    };
}
