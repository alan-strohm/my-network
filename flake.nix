{
  description = "Home network documentation and read-only CLI tools";

  inputs = {};

  outputs = { self }: {
    homeManagerModules.default = import ./nix/home-manager.nix {
      repoRoot = self;
    };
  };
}
