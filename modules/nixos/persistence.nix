{ lib, ... }:
{
  options.homelab.persistence.paths = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    description = "Persistent application paths to include in host backups.";
  };
}
