{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.homelab.services.dufs;
  homelabLib = import ../../../../lib { inherit lib; };
in
{
  options.homelab.services.dufs = {
    enable = lib.mkEnableOption "the read-only Dufs file server";

    listenAddress = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Address on which Dufs listens.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 5000;
      description = "Dufs listen port.";
    };

    directory = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/dufs";
      description = "Directory served read-only by Dufs.";
    };

    user = lib.mkOption {
      type = lib.types.str;
      default = "nobody";
      description = "System user running Dufs.";
    };

    group = lib.mkOption {
      type = lib.types.str;
      default = "nobody";
      description = "System group running Dufs.";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.dufs = {
      description = "Read-only Dufs file server";
      wantedBy = [ "multi-user.target" ];
      unitConfig.RequiresMountsFor = [ cfg.directory ];

      serviceConfig =
        homelabLib.hardenedServiceConfig
        // homelabLib.memorySlice {
          high = "48M";
          max = "64M";
          swap = "32M";
        }
        // {
          ExecStart = "${pkgs.dufs}/bin/dufs --bind ${cfg.listenAddress} --port ${toString cfg.port} ${cfg.directory}";
          User = cfg.user;
          Group = cfg.group;
          UMask = "0027";
          Restart = "on-failure";
          RestartSec = "5s";
          ReadOnlyPaths = [ cfg.directory ];
        };
    };
  };
}
