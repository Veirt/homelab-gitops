{ config, lib, ... }:
(import ../../../../lib { inherit lib; }).mkQuadletService {
  attrName = "silverbullet";
  description = "SilverBullet personal knowledge management";
  enableDescription = "the SilverBullet Podman Quadlet";
  image = "ghcr.io/silverbulletmd/silverbullet:3.0.1-slim";
  requiresMountsFor = [ "/var/lib/silverbullet" ];
  persistencePaths = [ "/var/lib/silverbullet" ];
  containerConfig = cfg: {
    pull = "missing";
    environments = {
      PUID = "1000";
      PGID = "1000";
      SB_RUNTIME_API = "0";
    };
    volumes = [ "/var/lib/silverbullet:/data" ];
    publishPorts = [ "${cfg.listenAddress}:3001:3000" ];
  };
} { inherit config; }
