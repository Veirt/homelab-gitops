{ config, lib, ... }:
let
  cfg = config.homelab.services.victoriaLogs;
  execArgs = [
    "-storageDataPath=/victoria-logs-data"
    "-retentionPeriod=${cfg.retentionPeriod}"
    "-memory.allowedPercent=${toString cfg.memoryAllowedPercent}"
  ]
  ++ cfg.extraArgs;
in
{
  options.homelab.services.victoriaLogs = {
    enable = lib.mkEnableOption "the VictoriaLogs Podman Quadlet";

    listenAddress = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Host address on which VictoriaLogs publishes port 9428.";
    };

    network = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional Podman Quadlet network unit for VictoriaLogs.";
    };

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

  config = lib.mkIf cfg.enable {
    systemd.tmpfiles.rules = [
      "d /var/lib/victoria-logs 0750 1000 1000 -"
    ];

    environment.etc."containers/systemd/victoria-logs.container".text =
      builtins.replaceStrings
        [ "@LISTEN_ADDRESS@" "@NETWORK@" "@EXEC_ARGS@" ]
        [
          cfg.listenAddress
          (lib.optionalString (cfg.network != null) "Network=${cfg.network}\n")
          (lib.concatStringsSep " " execArgs)
        ]
        (builtins.readFile ./victoria-logs.container);
  };
}
