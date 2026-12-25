{
  description = "Reusable NixOS service modules for homelab deployments";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    quadlet-nix.url = "github:SEIAROTg/quadlet-nix";
  };

  outputs =
    {
      self,
      nixpkgs,
      quadlet-nix,
    }:
    let
      system = "x86_64-linux";
      serviceEntries = builtins.readDir ./modules/nixos/services;
      serviceNames = builtins.filter (
        name:
        serviceEntries.${name} == "directory"
        && builtins.pathExists (./modules/nixos/services + "/${name}/default.nix")
      ) (builtins.attrNames serviceEntries);
      serviceModules = nixpkgs.lib.genAttrs serviceNames (name: ./modules/nixos/services + "/${name}");
    in
    {
      lib = import ./lib { inherit (nixpkgs) lib; };

      nixosModules = serviceModules // {
        persistence = ./modules/nixos/persistence.nix;
        default = {
          imports = [
            quadlet-nix.nixosModules.quadlet
            ./modules/nixos/default.nix
          ];
        };
      };

      formatter.${system} = nixpkgs.legacyPackages.${system}.nixfmt-tree;

      checks.${system} = import ./checks {
        inherit
          nixpkgs
          self
          quadlet-nix
          system
          ;
      };
    };
}
