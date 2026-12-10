{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.homelab.services.grafana;
  homelabLib = import ../../../../lib { inherit lib; };
  inherit (lib) types mkOption optionalAttrs;
  opt =
    type: default: description:
    mkOption { inherit type default description; };
  strOpt = opt types.str;
  nullStrOpt = opt (types.nullOr types.str) null;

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

  mkDatasource =
    name: type: uid: url: extra:
    {
      inherit
        name
        type
        uid
        url
        ;
      access = "proxy";
      editable = false;
      version = 1;
    }
    // extra;

  datasourcesConfig = {
    apiVersion = 1;
    prune = true;
    datasources = [
      (mkDatasource "prometheus" "prometheus" "cec75o5s6dkowe" cfg.prometheusUrl { isDefault = false; })
      (mkDatasource "victoriametrics-metrics-datasource" "prometheus" "bec75ss62w2rkc"
        cfg.victoriaMetricsUrl
        { isDefault = true; }
      )
    ]
    ++ lib.optional (cfg.lokiUrl != null) (mkDatasource "loki" "loki" "aey67hf9as6wwa" cfg.lokiUrl { })
    ++ lib.optional (cfg.victoriaLogsUrl != null) (
      mkDatasource "victorialogs" "victoriametrics-logs-datasource" cfg.victoriaLogsUid
        cfg.victoriaLogsUrl
        { }
    )
    ++ lib.optional (cfg.pyroscopeUrl != null) (
      mkDatasource "pyroscope" "grafana-pyroscope-datasource" cfg.pyroscopeUid cfg.pyroscopeUrl { }
    );
  };

  hasDashboards = dashboardDirectory != null;
  unitDeps = [ "network-online.target" ] ++ lib.optional hasDashboards "grafana-dashboards.service";
in
{
  options.homelab.services.grafana = {
    enable = lib.mkEnableOption "the Grafana Podman Quadlet";
    listenAddress = strOpt "127.0.0.1" "Host address on which Grafana publishes port 3000.";
    domain = strOpt "localhost" "External hostname configured in Grafana.";
    rootUrl = strOpt "http://localhost:3000/" "External URL configured in Grafana.";
    prometheusUrl = strOpt "http://127.0.0.1:9090" "URL for the Prometheus-compatible scrape service.";
    victoriaMetricsUrl = strOpt "http://127.0.0.1:8428" "URL for VictoriaMetrics.";
    lokiUrl = opt (types.nullOr types.str) "http://127.0.0.1:3100" "Optional URL for Loki.";
    victoriaLogsUrl = nullStrOpt "Optional URL for VictoriaLogs.";
    victoriaLogsUid = strOpt "victorialogs" "Grafana datasource UID for VictoriaLogs.";
    pyroscopeUrl = nullStrOpt "Optional URL for Grafana Pyroscope.";
    pyroscopeUid = strOpt "pyroscope" "Grafana datasource UID for Pyroscope.";
    environmentFile = nullStrOpt "Optional environment file passed to the Grafana container.";
    installPlugins = opt (types.listOf types.str) (lib.optional (
      cfg.victoriaLogsUrl != null
    ) "victoriametrics-logs-datasource") "Grafana plugins to install via GF_INSTALL_PLUGINS.";
    disablePlugins = opt (types.listOf types.str) [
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
    ] "Bundled or installed Grafana plugin IDs to disable via GF_PLUGINS_DISABLE_PLUGINS.";
    goMemLimit = strOpt "384MiB" "Go soft memory limit (GOMEMLIMIT) for Grafana.";
    dashboards = opt (types.attrsOf types.path) { } ''
      Dashboard JSON files keyed by paths relative to the provisioned dashboard
      root. Directory names become Grafana folders.
    '';
  };

  config = lib.mkIf cfg.enable {
    # Keep the mounted directory stable; Grafana polls it while this service
    # refreshes the files from the immutable Nix bundle.
    systemd.services.grafana-dashboards = lib.mkIf hasDashboards {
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
        Wants = unitDeps;
        After = unitDeps;
        RequiresMountsFor = [ "/var/lib/grafana" ];
      };

      containerConfig = {
        image = "docker.io/grafana/grafana:13.4.0";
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
        // optionalAttrs (cfg.installPlugins != [ ]) {
          GF_INSTALL_PLUGINS = lib.concatStringsSep "," cfg.installPlugins;
        }
        // optionalAttrs (cfg.disablePlugins != [ ]) {
          GF_PLUGINS_DISABLE_PLUGINS = lib.concatStringsSep "," cfg.disablePlugins;
        };
        environmentFiles = lib.optional (cfg.environmentFile != null) cfg.environmentFile;
        volumes = [
          "/var/lib/grafana:/var/lib/grafana"
          "/etc/grafana/provisioning/datasources/homelab.yaml:/etc/grafana/provisioning/datasources/homelab.yaml:ro"
          "/etc/grafana/provisioning/dashboards/homelab.yaml:/etc/grafana/provisioning/dashboards/homelab.yaml:ro"
        ]
        ++ lib.optional hasDashboards "/run/grafana-dashboards:/etc/grafana/dashboards:ro";
        publishPorts = [ "${cfg.listenAddress}:3000:3000" ];
      };

      serviceConfig = homelabLib.memorySlice "512M" "768M" "256M" // {
        Restart = "on-failure";
        RestartSec = 5;
        TimeoutStartSec = 120;
      };
    };

    environment.etc = {
      "grafana/provisioning/datasources/homelab.yaml".text = lib.generators.toYAML { } datasourcesConfig;
      "grafana/provisioning/dashboards/homelab.yaml".source = ./dashboards.yaml;
    }
    // optionalAttrs hasDashboards {
      "grafana/dashboards".source = dashboardDirectory;
    };

    homelab.persistence.paths = [
      "/var/lib/grafana"
    ]
    ++ lib.optional (cfg.environmentFile != null) cfg.environmentFile;
  };
}
