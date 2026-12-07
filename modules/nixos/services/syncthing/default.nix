{ config, lib, ... }:
let
  cfg = config.homelab.services.syncthing;
  homelabLib = import ../../../../lib { inherit lib; };
in
{
  options.homelab.services.syncthing = {
    enable = lib.mkEnableOption "Syncthing file synchronization";

    user = lib.mkOption {
      type = lib.types.str;
      default = "syncthing";
      description = "System user running Syncthing.";
    };

    group = lib.mkOption {
      type = lib.types.str;
      default = "syncthing";
      description = "System group running Syncthing.";
    };

    dataDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/syncthing";
      description = "Syncthing data directory.";
    };

    configDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/syncthing/.config/syncthing";
      description = "Syncthing configuration directory.";
    };

    guiAddress = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1:8384";
      description = "Address and port for the Syncthing web GUI.";
    };

    openDefaultPorts = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether Syncthing should open its default discovery and sync ports.";
    };

    overrideDevices = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether declarative device definitions replace runtime state.";
    };

    overrideFolders = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether declarative folder definitions replace runtime state.";
    };

    goMemLimit = lib.mkOption {
      type = lib.types.str;
      default = "256MiB";
      description = "Go soft memory limit (GOMEMLIMIT) for Syncthing.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.syncthing = {
      enable = true;
      inherit (cfg)
        user
        group
        dataDir
        configDir
        guiAddress
        openDefaultPorts
        overrideDevices
        overrideFolders
        ;
    };

    systemd.services.syncthing = {
      environment.GOMEMLIMIT = cfg.goMemLimit;
      serviceConfig = homelabLib.memorySlice {
        high = "384M";
        max = "768M";
        swap = "256M";
      };
    };

    # This includes Syncthing's identity/config and its local index. Folder
    # contents outside dataDir remain the responsibility of their storage.
    homelab.persistence.paths = [ cfg.dataDir ];
  };
}
