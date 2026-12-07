# My Homelab

This repository contains the public, reusable NixOS service modules for my
homelab, packaged as a Nix flake. Host-specific configurations, secrets,
firewall rules, reverse proxy routes, and backups live in a separate private
repository.

## Flake Usage

Import either the full module collection (`nixosModules.default`, which exposes
all `homelab.services.*` options disabled by default) or individual service
modules alongside `nixosModules.persistence` and `quadlet-nix`:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    homelab-gitops = {
      url = "github:Veirt/homelab-gitops";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, homelab-gitops, ... }: {
    nixosConfigurations.example = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        homelab-gitops.nixosModules.default
        {
          homelab.services.vaultwarden = {
            enable = true;
            domain = "https://vault.example.com";
          };
        }
      ];
    };
  };
}
```

## Available Modules

All 16 modules under `modules/nixos/services/` are disabled by default and
configured under `homelab.services.<name>`:

| Module | Option Prefix | Runtime | Description |
| --- | --- | --- | --- |
| `blackbox-exporter` | `homelab.services.blackboxExporter` | Podman Quadlet | Prometheus Blackbox Exporter for HTTP/DNS/TCP probing. |
| `deeptutor` | `homelab.services.deeptutor` | Podman Quadlet | DeepTutor AI-powered learning workspace. |
| `dufs` | `homelab.services.dufs` | Systemd (native) | Lightweight read-only file server. |
| `grafana` | `homelab.services.grafana` | Podman Quadlet | Dashboards and visualization with declarative datasources and folders. |
| `jellyfin` | `homelab.services.jellyfin` | NixOS (`services.jellyfin`) | Media server with hardware transcoding group support. |
| `loki` | `homelab.services.loki` | Podman Quadlet | Log aggregation backend with TSDB v13 storage. |
| `miniserve` | `homelab.services.miniserve` | Systemd (native) | Minimal read-only HTTP file server. |
| `ntfy` | `homelab.services.ntfy` | NixOS (`services.ntfy-sh`) | Push notification server. |
| `searxng` | `homelab.services.searxng` | Podman Quadlet | Privacy-focused metasearch engine with `searxng_serpapi` plugin. |
| `silverbullet` | `homelab.services.silverbullet` | Podman Quadlet | Personal knowledge management and Markdown workspace. |
| `syncthing` | `homelab.services.syncthing` | NixOS (`services.syncthing`) | Continuous peer-to-peer file synchronization. |
| `vaultwarden` | `homelab.services.vaultwarden` | Podman Quadlet | Bitwarden-compatible password manager. |
| `vesta` | `homelab.services.vesta` | Podman Quadlet | Homelab service dashboard. |
| `victoria-logs` | `homelab.services.victoriaLogs` | Podman Quadlet | Single-node log database. |
| `victoria-metrics` | `homelab.services.victoriaMetrics` | Podman Quadlet | Single-node time-series metrics database. |
| `wakapi` | `homelab.services.wakapi` | Podman Quadlet | WakaTime-compatible coding activity tracker. |

## Validation

```sh
nix fmt -- --ci
nix flake check
```
