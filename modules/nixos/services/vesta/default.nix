{ config, lib, ... }:
(import ../../../../lib { inherit lib; }).mkQuadletService {
  attrName = "vesta";
  description = "Vesta service dashboard";
  documentation = "https://github.com/Veirt/vesta";
  enableDescription = "the Vesta dashboard Quadlet";
  image = "ghcr.io/veirt/vesta:latest";
  listenAddressDescription = "Host address on which Vesta publishes its port.";
  portDefault = 8450;
  portDescription = "LAN port published for Vesta.";
  extraOptions.timeZone = lib.mkOption {
    type = lib.types.str;
    default = "UTC";
    description = "Time zone used by Vesta.";
  };
  requiresMountsFor = [ "/var/lib/vesta" ];
  memory = {
    high = "128M";
    max = "256M";
    swap = "128M";
  };
  restartSec = 10;
  persistencePaths = [ "/var/lib/vesta" ];
  containerConfig = cfg: {
    pull = "missing";
    environments = {
      VESTA_COOKIE_SECURE = "true";
      VESTA_PLUGINS = "/data/plugins";
      TZ = cfg.timeZone;
    };
    volumes = [ "/var/lib/vesta:/data" ];
    publishPorts = [ "${cfg.listenAddress}:${toString cfg.port}:3000" ];
  };
} { inherit config; }
