{ config, lib, ... }:
(import ../../../../lib { inherit lib; }).mkQuadletService {
  attrName = "vesta";
  description = "Vesta service dashboard";
  documentation = "https://github.com/Veirt/vesta";
  enableDescription = "the Vesta dashboard Quadlet";
  image = "ghcr.io/veirt/vesta:latest";
  portDefault = 8450;
  extraOptions.timeZone = lib.mkOption {
    type = lib.types.str;
    default = "UTC";
    description = "Time zone used by Vesta.";
  };
  requiresMountsFor = [ "/var/lib/vesta" ];
  restartSec = 10;
  persistencePaths = [ "/var/lib/vesta" ];
  containerConfig = cfg: {
    pull = "missing";
    autoUpdate = "registry";
    environments = {
      VESTA_COOKIE_SECURE = "true";
      VESTA_PLUGINS = "/data/plugins";
      TZ = cfg.timeZone;
    };
    volumes = [ "/var/lib/vesta:/data" ];
    publishPorts = [ "${cfg.listenAddress}:${toString cfg.port}:3000" ];
  };
} { inherit config; }
