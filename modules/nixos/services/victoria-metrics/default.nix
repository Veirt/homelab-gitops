{ config, lib, ... }:
(import ../../../../lib { inherit lib; }).mkQuadletService {
  attrName = "victoriaMetrics";
  unitName = "victoria-metrics";
  description = "VictoriaMetrics single-node time-series database";
  enableDescription = "the VictoriaMetrics Podman Quadlet";
  image = "docker.io/victoriametrics/victoria-metrics:v1.157.0";
  listenAddressDescription = "Host address on which VictoriaMetrics publishes port 8428.";
  hasNetwork = true;
  networkDescription = "Optional Podman Quadlet network unit for VictoriaMetrics.";
  extraOptions = {
    scrapeConfigFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Optional Prometheus-compatible scrape configuration file.";
    };
    memoryAllowedPercent = lib.mkOption {
      type = lib.types.ints.between 1 100;
      default = 40;
      description = "Maximum percentage of available memory VictoriaMetrics may use for caches.";
    };
    extraArgs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Additional command-line flags passed to VictoriaMetrics.";
    };
  };
  requiresMountsFor = [ "/var/lib/victoria-metrics" ];
  memory = {
    high = "384M";
    max = "640M";
    swap = "256M";
  };
  persistencePaths = [ "/var/lib/victoria-metrics" ];
  containerConfig = cfg: {
    exec = [
      "-storageDataPath=/victoria-metrics-data"
      "-retentionPeriod=1y"
      "-memory.allowedPercent=${toString cfg.memoryAllowedPercent}"
    ]
    ++ lib.optional (
      cfg.scrapeConfigFile != null
    ) "-promscrape.config=/etc/victoria-metrics/promscrape.yml"
    ++ cfg.extraArgs;
    volumes =
      lib.optional (
        cfg.scrapeConfigFile != null
      ) "/etc/victoria-metrics/promscrape.yml:/etc/victoria-metrics/promscrape.yml:ro"
      ++ [ "/var/lib/victoria-metrics:/victoria-metrics-data" ];
    publishPorts = [ "${cfg.listenAddress}:8428:8428" ];
  };
  extraConfig = cfg: {
    environment.etc = lib.optionalAttrs (cfg.scrapeConfigFile != null) {
      "victoria-metrics/promscrape.yml".source = cfg.scrapeConfigFile;
    };
  };
} { inherit config; }
