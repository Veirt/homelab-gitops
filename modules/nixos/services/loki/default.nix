{ config, lib, ... }:
(import ../../../../lib { inherit lib; }).mkQuadletService {
  attrName = "loki";
  description = "Loki log aggregation";
  enableDescription = "the Loki Podman Quadlet";
  image = "docker.io/grafana/loki:3.7.10";
  goMemLimitDefault = "256MiB";
  requiresMountsFor = [ "/var/lib/loki" ];
  memory = [
    "256M"
    "512M"
    "256M"
  ];
  persistencePaths = [ "/var/lib/loki" ];
  containerConfig = cfg: {
    environments.GOMEMLIMIT = cfg.goMemLimit;
    exec = "-config.file=/etc/loki/config.yaml";
    volumes = [
      "/var/lib/loki:/loki"
      "/etc/loki/config.yaml:/etc/loki/config.yaml:ro"
    ];
    publishPorts = [ "${cfg.listenAddress}:3100:3100" ];
  };
  extraConfig = _: {
    environment.etc."loki/config.yaml".source = ./config.yaml;
  };
} { inherit config; }
