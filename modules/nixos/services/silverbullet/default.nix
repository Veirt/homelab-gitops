{ config, lib, ... }:
(import ../../../../lib { inherit lib; }).mkQuadletService {
  attrName = "silverbullet";
  description = "SilverBullet personal knowledge management";
  enableDescription = "the SilverBullet Podman Quadlet";
  image = "ghcr.io/silverbulletmd/silverbullet:3.0.1-slim";
  listenAddressDescription = "Host address on which SilverBullet publishes port 3001.";
  requiresMountsFor = [ "/var/lib/silverbullet" ];
  memory = {
    high = "128M";
    max = "256M";
    swap = "128M";
  };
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
