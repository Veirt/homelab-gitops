---
name: nixos-module-conventions
description: How a NixOS service module is built in this repo. Use when adding, changing, or reviewing a module under modules/nixos/services/.
---

# NixOS service modules

This repository is a Nix flake exporting reusable NixOS service modules (`nixosModules.<name>`, `nixosModules.default`, `nixosModules.persistence`), pure helpers (`lib`), `formatter`, and evaluation `checks`. Host wiring, secrets, firewall rules, and deployment live in `homelab-gitops-private`.

## Shape

- One directory per service: `modules/nixos/services/<service>/default.nix` plus any static config files (e.g. `config.yaml`, `blackbox.yml`, `dashboards.yaml`).
- Services are auto-discovered from subdirectories by both `modules/nixos/services/default.nix` and `flake.nix` (`nixosModules.<service>`); no manual export line is needed.
- For standard Podman Quadlet services, use `mkQuadletService` from `lib/default.nix` (`(import ../../../../lib { inherit lib; }).mkQuadletService`), backed by `SEIAROTg/quadlet-nix` (`virtualisation.quadlet.containers.<unitName>`).
- For native systemd/NixOS services with security sandboxes or `apps.slice` limits, reuse `hardenedServiceConfig` and `memorySlice` from `lib/default.nix`.
- Options live under `homelab.services.<service>`: `enable = lib.mkEnableOption "..."`, `listenAddress` (defaulting to `"127.0.0.1"` unless container-internal), optional `port`, `network`, `environmentFile`, `goMemLimit`, and service-specific typed `lib.mkOption` values with defaults and descriptions.
- Guard all configuration (including `homelab.persistence.paths` and `environment.etc`) strictly with `lib.mkIf cfg.enable`.
- `modules/nixos/default.nix` / `modules/nixos/services/default.nix` must remain neutral: **never** auto-enable services, open firewall ports unconditionally, or declare host-specific persistence paths or drop-ins there.

## What belongs here

- The service definition (`default.nix`) and its static configuration files.
- The service's `homelab.persistence.paths` entries inside `lib.mkIf cfg.enable`. Let the app/systemd manage state directories; don't guess ownership with `systemd.tmpfiles.rules`.
- Optional hooks such as `environmentFile` (`nullOr str`, default `null`), `network` (`nullOr str`, default `null`), and `listenAddress`.

## What does not

- Hardcoded host secret paths, secrets, or secret references. Pass `environmentFile` from the private repo.
- Unconditional firewall ports, hostnames, backup schedules, or private host overrides.
- Raw `.container` template files with `builtins.replaceStrings` placeholders.

## Images & Renovate

- Keep container `image` values as plain double-quoted strings (`image = "ghcr.io/..."`) in `.nix` files. `renovate.json` uses a `customManagers` regex to detect `image = "<depName>:<tag>"` in `*.nix` files.
- Pin explicit image tags (avoid floating `:latest` tags for new or versioned upstream images).

## Validation

- Update `checks/default.nix` whenever adding or modifying a service module (`eval-all-disabled` and `eval-all-enabled`).
- Run `nix fmt -- --ci` and `nix flake check` before committing; GitHub Actions runs both on pushes to `master` and pull requests.
