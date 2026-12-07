{ config, lib, ... }:
(import ../../../../lib { inherit lib; }).mkQuadletService {
  attrName = "victoriaLogs";
  unitName = "victoria-logs";
  description = "VictoriaLogs single-node log database";
  enableDescription = "the VictoriaLogs Podman Quadlet";
  image = "docker.io/victoriametrics/victoria-logs:v1.55.0";
  listenAddressDescription = "Host address on which VictoriaLogs publishes port 9428.";
  hasNetwork = true;
  networkDescription = "Optional Podman Quadlet network unit for VictoriaLogs.";
  extraOptions = {
    retentionPeriod = lib.mkOption {
      type = lib.types.str;
      default = "30d";
      description = "Log retention period for VictoriaLogs.";
    };
    memoryAllowedPercent = lib.mkOption {
      type = lib.types.ints.between 1 100;
      default = 25;
      description = "Maximum percentage of available memory VictoriaLogs may use for caches.";
    };
    extraArgs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Additional command-line flags passed to VictoriaLogs.";
    };
  };
  requiresMountsFor = [ "/var/lib/victoria-logs" ];
  memory = {
    high = "128M";
    max = "256M";
    swap = "128M";
  };
  persistencePaths = [ "/var/lib/victoria-logs" ];
  containerConfig = cfg: {
    exec = [
      "-storageDataPath=/victoria-logs-data"
      "-retentionPeriod=${cfg.retentionPeriod}"
      "-memory.allowedPercent=${toString cfg.memoryAllowedPercent}"
    ]
    ++ cfg.extraArgs;
    volumes = [ "/var/lib/victoria-logs:/victoria-logs-data" ];
    publishPorts = [ "${cfg.listenAddress}:9428:9428" ];
  };
} { inherit config; }
