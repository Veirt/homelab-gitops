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
    in
    {
      lib = import ./lib { inherit (nixpkgs) lib; };

      nixosModules = {
        blackbox-exporter = ./modules/nixos/services/blackbox-exporter;
        deeptutor = ./modules/nixos/services/deeptutor;
        dufs = ./modules/nixos/services/dufs;
        grafana = ./modules/nixos/services/grafana;
        jellyfin = ./modules/nixos/services/jellyfin;
        loki = ./modules/nixos/services/loki;
        miniserve = ./modules/nixos/services/miniserve;
        ntfy = ./modules/nixos/services/ntfy;
        searxng = ./modules/nixos/services/searxng;
        silverbullet = ./modules/nixos/services/silverbullet;
        syncthing = ./modules/nixos/services/syncthing;
        vaultwarden = ./modules/nixos/services/vaultwarden;
        vesta = ./modules/nixos/services/vesta;
        victoria-logs = ./modules/nixos/services/victoria-logs;
        victoria-metrics = ./modules/nixos/services/victoria-metrics;
        wakapi = ./modules/nixos/services/wakapi;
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
