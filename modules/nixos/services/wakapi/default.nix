{ config, lib, ... }:
(import ../../../../lib { inherit lib; }).mkQuadletService {
  attrName = "wakapi";
  description = "Wakapi coding activity tracker";
  enableDescription = "the Wakapi Podman Quadlet";
  image = "ghcr.io/muety/wakapi:2.18.2";
  portDefault = 13000;
  goMemLimitDefault = "128MiB";
  hasEnvironmentFile = true;
  requiresMountsFor = [ "/var/lib/wakapi" ];
  persistencePaths = [ "/var/lib/wakapi" ];
  containerConfig = cfg: {
    pull = "missing";
    environments.GOMEMLIMIT = cfg.goMemLimit;
    volumes = [ "/var/lib/wakapi:/data" ];
    publishPorts = [ "${cfg.listenAddress}:${toString cfg.port}:3000" ];
  };
} { inherit config; }
