{ config, lib, ... }:
(import ../../../../lib { inherit lib; }).mkQuadletService {
  attrName = "blackboxExporter";
  unitName = "blackbox-exporter";
  description = "Prometheus Blackbox Exporter";
  enableDescription = "the Blackbox Exporter Podman Quadlet";
  image = "ghcr.io/prometheus/blackbox-exporter:v0.29.1";
  listenAddressDefault = ":9115";
  listenAddressDescription = "Address on which Blackbox Exporter listens inside its container.";
  hasNetwork = true;
  networkDescription = "Optional Podman Quadlet network unit for Blackbox Exporter.";
  extraOptions = {
    ipAddress = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional static IPv4 address on the configured Podman network.";
    };
    dnsServer = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional DNS server for probe target lookups.";
    };
    configFile = lib.mkOption {
      type = lib.types.path;
      default = ./blackbox.yml;
      description = "Blackbox Exporter module configuration file.";
    };
  };
  memory = {
    high = "64M";
    max = "128M";
    swap = "64M";
  };
  containerConfig = cfg: {
    ip = cfg.ipAddress;
    dns = lib.optional (cfg.dnsServer != null) cfg.dnsServer;
    exec = [
      "--config.file=/etc/blackbox_exporter/blackbox.yml"
      "--web.listen-address=${cfg.listenAddress}"
    ];
    volumes = [ "/etc/blackbox-exporter/blackbox.yml:/etc/blackbox_exporter/blackbox.yml:ro" ];
  };
  extraConfig = cfg: {
    # Route the config through a stable /etc path; binding the flake input's
    # store path breaks the next container recreate after nix gc removes it.
    environment.etc."blackbox-exporter/blackbox.yml".source = cfg.configFile;
  };
} { inherit config; }
