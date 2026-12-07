{ config, lib, ... }:
(import ../../../../lib { inherit lib; }).mkQuadletService {
  attrName = "wakapi";
  description = "Wakapi coding activity tracker";
  enableDescription = "the Wakapi Podman Quadlet";
  image = "ghcr.io/muety/wakapi:2.18.2";
  listenAddressDescription = "Host address on which the Wakapi container publishes its port.";
  portDefault = 13000;
  portDescription = "LAN port published for Wakapi.";
  goMemLimitDefault = "128MiB";
  goMemLimitDescription = "Go soft memory limit (GOMEMLIMIT) for Wakapi.";
  hasEnvironmentFile = true;
  requiresMountsFor = [ "/var/lib/wakapi" ];
  memory = {
    high = "128M";
    max = "256M";
    swap = "128M";
  };
  persistencePaths = [ "/var/lib/wakapi" ];
  containerConfig = cfg: {
    pull = "missing";
    environments.GOMEMLIMIT = cfg.goMemLimit;
    volumes = [ "/var/lib/wakapi:/data" ];
    publishPorts = [ "${cfg.listenAddress}:${toString cfg.port}:3000" ];
  };
} { inherit config; }
