{ config, lib, ... }:
(import ../../../../lib { inherit lib; }).mkQuadletService {
  attrName = "vaultwarden";
  description = "Vaultwarden password manager";
  enableDescription = "the Vaultwarden Podman Quadlet";
  image = "docker.io/vaultwarden/server:1.37.5";
  listenAddressDescription = "Host address on which Vaultwarden publishes port 8222.";
  extraOptions.domain = lib.mkOption {
    type = lib.types.str;
    default = "https://localhost";
    description = "External HTTPS URL used by Vaultwarden.";
  };
  requiresMountsFor = [ "/var/lib/vaultwarden" ];
  memory = {
    high = "128M";
    max = "256M";
    swap = "128M";
  };
  persistencePaths = [ "/var/lib/vaultwarden" ];
  containerConfig = cfg: {
    environments = {
      DOMAIN = cfg.domain;
      # uid 1000 cannot bind ports <1024 inside the container (rootful podman
      # does not lower ip_unprivileged_port_start for --user), so serve on an
      # unprivileged port and publish 8222 -> 8080.
      ROCKET_PORT = "8080";
    };
    volumes = [ "/var/lib/vaultwarden:/data" ];
    publishPorts = [ "${cfg.listenAddress}:8222:8080" ];
  };
} { inherit config; }
