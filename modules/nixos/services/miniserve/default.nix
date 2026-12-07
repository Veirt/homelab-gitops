{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.homelab.services.miniserve;
  homelabLib = import ../../../../lib { inherit lib; };
in
{
  options.homelab.services.miniserve = {
    enable = lib.mkEnableOption "the read-only Miniserve file server";

    listenAddress = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Address on which Miniserve listens.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 8082;
      description = "Miniserve listen port.";
    };

    shareDirectory = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/miniserve/share";
      description = "Directory served read-only by Miniserve.";
    };
  };

  config = lib.mkIf cfg.enable {
    users.groups.miniserve = { };
    users.users.miniserve = {
      isSystemUser = true;
      group = "miniserve";
      home = "/var/lib/miniserve";
    };

    systemd.services.miniserve = {
      description = "Loopback-only read-only Miniserve";
      wantedBy = [ "multi-user.target" ];

      serviceConfig =
        homelabLib.hardenedServiceConfig
        // homelabLib.memorySlice {
          high = "48M";
          max = "64M";
          swap = "32M";
        }
        // {
          ExecStart = "${pkgs.miniserve}/bin/miniserve --interfaces ${cfg.listenAddress} --port ${toString cfg.port} ${cfg.shareDirectory}";
          User = "miniserve";
          Group = "miniserve";
          UMask = "0077";
          StateDirectory = "miniserve";
          StateDirectoryMode = "0700";
          Restart = "on-failure";
          RestartSec = "5s";
          ReadOnlyPaths = [ cfg.shareDirectory ];
        };
    };

    homelab.persistence.paths = [ "/var/lib/miniserve" ];
  };
}
