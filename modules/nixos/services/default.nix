{ ... }:
let
  entries = builtins.readDir ./.;
  serviceDirs = builtins.filter (
    name: entries.${name} == "directory" && builtins.pathExists (./. + "/${name}/default.nix")
  ) (builtins.attrNames entries);
in
{
  imports = map (name: ./. + "/${name}") serviceDirs;
}
