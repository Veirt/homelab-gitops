{ lib, ... }:
{
  imports = [
    ./persistence.nix
    ./services
  ];

  virtualisation.quadlet.autoEscape = lib.mkDefault true;
}
