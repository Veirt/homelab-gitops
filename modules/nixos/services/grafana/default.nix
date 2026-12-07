{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.homelab.services.grafana;
  homelabLib = import ../../../../lib { inherit lib; };

  dashboardDirectory =
    if cfg.dashboards == { } then
      null
    else
      pkgs.runCommand "grafana-dashboards" { } ''
        mkdir -p "$out"
        ${lib.concatStringsSep "\n" (
          lib.mapAttrsToList (relativePath: source: ''
            target="$out"/${lib.escapeShellArg relativePath}
            install -D -m 0444 "${source}" "$target"
          '') cfg.dashboards
        )}
      '';

  datasourcesConfig = {
    apiVersion = 1;
    prune = true;
    datasources = [
      {
        name = "prometheus";
        type = "prometheus";
        uid = "cec75o5s6dkowe";
        access = "proxy";
        url = cfg.prometheusUrl;
        isDefault = false;
        editable = false;
        version = 1;
      }
      {
        name = "victoriametrics-metrics-datasource";
        type = "prometheus";
        uid = "bec75ss62w2rkc";
        access = "proxy";
        url = cfg.victoriaMetricsUrl;
        isDefault = true;
        editable = false;
        version = 1;
      }
    ]
    ++ lib.optional (cfg.lokiUrl != null) {
      name = "loki";
      type = "loki";
      uid = "aey67hf9as6wwa";
      access = "proxy";
      url = cfg.lokiUrl;
      editable = false;
      version = 1;
    }
    ++ lib.optional (cfg.victoriaLogsUrl != null) {
      name = "victorialogs";
      type = "victoriametrics-logs-datasource";
      uid = cfg.victoriaLogsUid;
      access = "proxy";
      url = cfg.victoriaLogsUrl;
      editable = false;
      version = 1;
    }
    ++ lib.optional (cfg.pyroscopeUrl != null) {
      name = "pyroscope";
      type = "grafana-pyroscope-datasource";
      uid = cfg.pyroscopeUid;
      access = "proxy";
      url = cfg.pyroscopeUrl;
      editable = false;
      version = 1;
    };
  };
in
{
  options.homelab.services.grafana = {
    enable = lib.mkEnableOption "the Grafana Podman Quadlet";

    listenAddress = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Host address on which Grafana publishes port 3000.";
    };

    domain = lib.mkOption {
      type = lib.types.str;
      default = "localhost";
      description = "External hostname configured in Grafana.";
    };

    rootUrl = lib.mkOption {
      type = lib.types.str;
      default = "http://localhost:3000/";
      description = "External URL configured in Grafana.";
    };

    prometheusUrl = lib.mkOption {
      type = lib.types.str;
      default = "http://127.0.0.1:9090";
      description = "URL for the Prometheus-compatible scrape service.";
    };

    victoriaMetricsUrl = lib.mkOption {
      type = lib.types.str;
      default = "http://127.0.0.1:8428";
      description = "URL for VictoriaMetrics.";
    };

    lokiUrl = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "http://127.0.0.1:3100";
      description = "Optional URL for Loki.";
    };

    victoriaLogsUrl = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional URL for VictoriaLogs.";
    };

    victoriaLogsUid = lib.mkOption {
      type = lib.types.str;
      default = "victorialogs";
      description = "Grafana datasource UID for VictoriaLogs.";
    };

    pyroscopeUrl = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional URL for Grafana Pyroscope.";
    };

    pyroscopeUid = lib.mkOption {
      type = lib.types.str;
      default = "pyroscope";
      description = "Grafana datasource UID for Pyroscope.";
    };

    environmentFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional environment file passed to the Grafana container.";
    };

    installPlugins = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = lib.optional (cfg.victoriaLogsUrl != null) "victoriametrics-logs-datasource";
      description = "Grafana plugins to install via GF_INSTALL_PLUGINS.";
    };

    disablePlugins = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "cloudwatch"
        "elasticsearch"
        "mssql"
        "mysql"
        "opentsdb"
        "stackdriver"
        "jaeger"
        "tempo"
        "zipkin"
        "influxdb"
      ];
      description = "Bundled or installed Grafana plugin IDs to disable via GF_PLUGINS_DISABLE_PLUGINS.";
    };

    goMemLimit = lib.mkOption {
      type = lib.types.str;
      default = "384MiB";
      description = "Go soft memory limit (GOMEMLIMIT) for Grafana.";
    };

    dashboards = lib.mkOption {
      type = lib.types.attrsOf lib.types.path;
      default = { };
      description = ''
        Dashboard JSON files keyed by paths relative to the provisioned dashboard
        root. Directory names become Grafana folders.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    # Keep the mounted directory stable; Grafana polls it while this service
    # refreshes the files from the immutable Nix bundle.
    systemd.services.grafana-dashboards = lib.mkIf (dashboardDirectory != null) {
      description = "Sync Grafana dashboards from the Nix store";
      wantedBy = [ "multi-user.target" ];
      before = [ "grafana.service" ];
      restartTriggers = [ dashboardDirectory ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        RuntimeDirectory = "grafana-dashboards";
        RuntimeDirectoryMode = "0755";
        RuntimeDirectoryPreserve = "yes";
        ExecStart = "${pkgs.rsync}/bin/rsync --archive --delete --chmod=Du=rwx,Dgo=rx,Fu=rw,Fgo=r ${dashboardDirectory}/ /run/grafana-dashboards/";
      };
    };

    virtualisation.quadlet.containers.grafana = {
      unitConfig = {
        Description = "Grafana dashboards and data visualization";
        Wants = [
          "network-online.target"
        ]
        ++ lib.optional (dashboardDirectory != null) "grafana-dashboards.service";
        After = [
          "network-online.target"
        ]
        ++ lib.optional (dashboardDirectory != null) "grafana-dashboards.service";
        RequiresMountsFor = [ "/var/lib/grafana" ];
      };

      containerConfig = {
        image = "docker.io/grafana/grafana:13.3.2";
        name = "grafana";
        user = "1000:1000";
        logDriver = "journald";
        environments = {
          GF_PATHS_PROVISIONING = "/etc/grafana/provisioning";
          GF_SERVER_DOMAIN = cfg.domain;
          GF_SERVER_ROOT_URL = cfg.rootUrl;
          GF_AUTH_ANONYMOUS_ENABLED = "false";
          GOMEMLIMIT = cfg.goMemLimit;
        }
        // lib.optionalAttrs (cfg.installPlugins != [ ]) {
          GF_INSTALL_PLUGINS = lib.concatStringsSep "," cfg.installPlugins;
        }
        // lib.optionalAttrs (cfg.disablePlugins != [ ]) {
          GF_PLUGINS_DISABLE_PLUGINS = lib.concatStringsSep "," cfg.disablePlugins;
        };
        environmentFiles = lib.optional (cfg.environmentFile != null) cfg.environmentFile;
        volumes = [
          "/var/lib/grafana:/var/lib/grafana"
          "/etc/grafana/provisioning/datasources/homelab.yaml:/etc/grafana/provisioning/datasources/homelab.yaml:ro"
          "/etc/grafana/provisioning/dashboards/homelab.yaml:/etc/grafana/provisioning/dashboards/homelab.yaml:ro"
        ]
        ++ lib.optional (dashboardDirectory != null) "/run/grafana-dashboards:/etc/grafana/dashboards:ro";
        publishPorts = [ "${cfg.listenAddress}:3000:3000" ];
      };

      serviceConfig =
        homelabLib.memorySlice {
          high = "512M";
          max = "768M";
          swap = "256M";
        }
        // {
          Restart = "on-failure";
          RestartSec = 5;
          TimeoutStartSec = 120;
        };
    };

    environment.etc = {
      "grafana/provisioning/datasources/homelab.yaml".text = lib.generators.toYAML { } datasourcesConfig;
      "grafana/provisioning/dashboards/homelab.yaml".source = ./dashboards.yaml;
    }
    // lib.optionalAttrs (dashboardDirectory != null) {
      "grafana/dashboards".source = dashboardDirectory;
    };

    homelab.persistence.paths = [
      "/var/lib/grafana"
    ]
    ++ lib.optional (cfg.environmentFile != null) cfg.environmentFile;
  };
}
