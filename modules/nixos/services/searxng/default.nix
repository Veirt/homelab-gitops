{
  config,
  lib,
  pkgs,
  ...
}:
let
  homelabLib = import ../../../../lib { inherit lib; };
  searxngSerpapiSrc = pkgs.fetchFromGitHub {
    owner = "Veirt";
    repo = "searxng-serpapi";
    tag = "v1.0.0";
    hash = "sha256-hFXTNxdQXVsgpyV2fBrluwwe4wYw6hfy9wahE08O+/8=";
  };
in
homelabLib.mkQuadletService {
  attrName = "searxng";
  description = "SearXNG metasearch engine";
  enableDescription = "the SearXNG Podman Quadlet";
  image = "ghcr.io/searxng/searxng:2026.11.11-248b8ffc0";
  listenAddressDescription = "Host address on which the SearXNG container publishes port 18888.";
  hasEnvironmentFile = true;
  requiresMountsFor = [ "/var/lib/searxng" ];
  memory = {
    high = "256M";
    max = "512M";
    swap = "256M";
  };
  persistencePaths = [ "/var/lib/searxng" ];
  containerConfig = cfg: {
    pull = "missing";
    environments = {
      PYTHONPATH = "/opt/searxng-plugins";
      FORCE_OWNERSHIP = "false";
      MALLOC_ARENA_MAX = "2";
    };
    volumes = [
      "/var/lib/searxng/config:/etc/searxng"
      "/etc/searxng/searxng_serpapi:/opt/searxng-plugins/searxng_serpapi:ro"
    ];
    publishPorts = [ "${cfg.listenAddress}:18888:8080" ];
  };
  extraConfig = _: {
    environment.etc."searxng/searxng_serpapi".source = "${searxngSerpapiSrc}/src/searxng_serpapi";
  };
} { inherit config; }
