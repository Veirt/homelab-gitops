{
  nixpkgs,
  self,
  quadlet-nix,
  system,
}:
let
  inherit (nixpkgs) lib;
  pkgs = nixpkgs.legacyPackages.${system};

  baseModule = {
    nixpkgs.hostPlatform = system;
    system.stateVersion = "26.05";
    boot.loader.grub.enable = false;
    fileSystems."/" = {
      device = "/dev/null";
      fsType = "ext4";
    };
  };

  evalConfig =
    extraModule:
    lib.nixosSystem {
      inherit system;
      modules = [
        self.nixosModules.default
        baseModule
        extraModule
      ];
    };

  disabledCfg = (evalConfig { }).config;

  enabledCfg =
    (evalConfig {
      homelab.services = {
        blackboxExporter = {
          enable = true;
          network = "monitoring.network";
          ipAddress = "10.89.0.10";
          dnsServer = "192.0.2.53";
        };
        deeptutor.enable = true;
        dufs.enable = true;
        grafana = {
          enable = true;
          domain = "grafana.example.test";
          rootUrl = "https://grafana.example.test/";
          victoriaLogsUrl = "http://127.0.0.1:9428";
          pyroscopeUrl = "http://127.0.0.1:4040";
          environmentFile = "/run/dummy.env";
          dashboards = {
            "Test/sample.json" = pkgs.writeText "sample-dashboard.json" "{}";
          };
        };
        jellyfin = {
          enable = true;
          mediaMounts = [ "/srv/media:/media" ];
          requiresMountsFor = [ "/srv/media" ];
        };
        loki.enable = true;
        miniserve.enable = true;
        ntfy = {
          enable = true;
          settings.base-url = "https://ntfy.example.test";
        };
        searxng = {
          enable = true;
          environmentFile = "/run/dummy.env";
        };
        silverbullet.enable = true;
        syncthing.enable = true;
        vaultwarden = {
          enable = true;
          domain = "https://vw.example.test";
        };
        vesta.enable = true;
        victoriaLogs = {
          enable = true;
          network = "monitoring.network";
          extraArgs = [ "-loggerLevel=INFO" ];
        };
        victoriaMetrics = {
          enable = true;
          network = "monitoring.network";
          scrapeConfigFile = pkgs.writeText "scrape.yml" "scrape_configs: []\n";
          extraArgs = [ "-loggerLevel=INFO" ];
        };
        wakapi = {
          enable = true;
          environmentFile = "/run/dummy.env";
        };
      };
    }).config;

  quadletEtc = lib.filterAttrs (
    name: _: lib.hasPrefix "containers/systemd/" name
  ) enabledCfg.environment.etc;
  quadletTexts = lib.mapAttrs (_: entry: entry.text) quadletEtc;
  unreplacedPlaceholders = lib.filterAttrs (_: text: builtins.match ".*@[A-Z_]+@.*" text != null) (
    quadletTexts
    // {
      "grafana/provisioning/datasources/homelab.yaml" =
        enabledCfg.environment.etc."grafana/provisioning/datasources/homelab.yaml".text;
    }
  );

  failedAssertions = map (a: a.message) (builtins.filter (a: !a.assertion) enabledCfg.assertions);

  checkedServices = [
    "blackbox-exporter"
    "deeptutor"
    "dufs"
    "grafana"
    "grafana-dashboards"
    "jellyfin"
    "loki"
    "miniserve"
    "ntfy-sh"
    "searxng"
    "silverbullet"
    "syncthing"
    "vaultwarden"
    "vesta"
    "victoria-logs"
    "victoria-metrics"
    "wakapi"
  ];

  evaluatedServices = builtins.deepSeq (map (
    name:
    let
      svc = enabledCfg.systemd.services.${name};
    in
    {
      inherit name;
      inherit (svc) unitConfig serviceConfig environment;
    }
  ) checkedServices) checkedServices;
in
{
  eval-all-disabled =
    assert disabledCfg.homelab.persistence.paths == [ ];
    assert disabledCfg.networking.firewall.allowedTCPPorts == [ ];
    assert disabledCfg.virtualisation.quadlet.containers == { };
    assert quadlet-nix ? nixosModules;
    pkgs.writeText "eval-all-disabled-summary" ''
      persistence.paths = []
      firewall.allowedTCPPorts = []
      quadlet.containers = {}
    '';

  eval-all-enabled =
    assert failedAssertions == [ ];
    assert unreplacedPlaceholders == { };
    assert builtins.length (builtins.attrNames quadletTexts) == 11;
    assert builtins.length enabledCfg.homelab.persistence.paths > 0;
    pkgs.writeText "eval-all-enabled-summary" ''
      quadlet units (${toString (builtins.length (builtins.attrNames quadletTexts))}):
      ${lib.concatStringsSep "\n" (builtins.attrNames quadletTexts)}

      checked systemd services (${toString (builtins.length evaluatedServices)}):
      ${lib.concatStringsSep "\n" evaluatedServices}

      persistence paths (${toString (builtins.length enabledCfg.homelab.persistence.paths)}):
      ${lib.concatStringsSep "\n" enabledCfg.homelab.persistence.paths}

      assertions passed: ${toString (builtins.length enabledCfg.assertions)}
    '';
}
