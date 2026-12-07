{ lib }:
let
  inherit (lib) types optionalAttrs mkOption;
  defaultMemory = [
    "128M"
    "256M"
    "128M"
  ];
  opt =
    type: default: description:
    mkOption { inherit type default description; };
in
rec {
  # Shared systemd security sandbox for read-only native file servers.
  hardenedServiceConfig = {
    NoNewPrivileges = true;
    PrivateDevices = true;
    PrivateTmp = true;
    ProtectControlGroups = true;
    ProtectHome = true;
    ProtectKernelModules = true;
    ProtectKernelTunables = true;
    ProtectSystem = "strict";
    RestrictAddressFamilies = [
      "AF_UNIX"
      "AF_INET"
      "AF_INET6"
    ];
    RestrictRealtime = true;
    RestrictSUIDSGID = true;
    LockPersonality = true;
    CapabilityBoundingSet = "";
    AmbientCapabilities = "";
  };

  # Standard apps.slice cgroup memory accounting for homelab services.
  memorySlice = high: max: swap: {
    Slice = "apps.slice";
    MemoryHigh = high;
    MemoryMax = max;
    MemorySwapMax = swap;
  };

  # Builder for standard homelab.services.<attrName> Podman Quadlet modules.
  mkQuadletService =
    {
      attrName,
      unitName ? attrName,
      description,
      documentation ? null,
      enableDescription ? "the ${unitName} Podman Quadlet",
      image,
      listenAddressDefault ? "127.0.0.1",
      portDefault ? null,
      hasNetwork ? false,
      hasEnvironmentFile ? false,
      goMemLimitDefault ? null,
      extraOptions ? { },
      requiresMountsFor ? [ ],
      memory ? defaultMemory,
      restartSec ? 5,
      timeoutStartSec ? 120,
      persistencePaths ? [ ],
      containerConfig ? (_: { }),
      unitConfig ? (_: { }),
      serviceConfig ? (_: { }),
      extraConfig ? (_: { }),
    }:
    { config, ... }:
    let
      cfg = config.homelab.services.${attrName};
      svcContainerCfg = containerConfig cfg;
      mem = builtins.elemAt memory;
    in
    {
      options.homelab.services.${attrName} = {
        enable = lib.mkEnableOption enableDescription;
        listenAddress = opt types.str listenAddressDefault "Host address on which ${unitName} listens.";
      }
      // optionalAttrs (portDefault != null) {
        port = opt types.port portDefault "Port published for ${unitName}.";
      }
      // optionalAttrs hasNetwork {
        network = opt (types.nullOr types.str) null "Optional Podman Quadlet network unit for ${unitName}.";
      }
      // optionalAttrs hasEnvironmentFile {
        environmentFile =
          opt (types.nullOr types.str) null
            "Optional environment file passed to the ${unitName} container.";
      }
      // optionalAttrs (goMemLimitDefault != null) {
        goMemLimit = opt types.str goMemLimitDefault "Go soft memory limit (GOMEMLIMIT) for ${unitName}.";
      }
      // extraOptions;

      config = lib.mkIf cfg.enable (
        lib.mkMerge [
          {
            virtualisation.quadlet.containers.${unitName} = {
              unitConfig = {
                Description = description;
                Wants = [ "network-online.target" ];
                After = [ "network-online.target" ];
              }
              // optionalAttrs (documentation != null) { Documentation = documentation; }
              // optionalAttrs (requiresMountsFor != [ ]) { RequiresMountsFor = requiresMountsFor; }
              // unitConfig cfg;

              containerConfig = {
                inherit image;
                name = unitName;
                user = "1000:1000";
                logDriver = "journald";
              }
              // svcContainerCfg
              // optionalAttrs (hasNetwork && cfg.network != null) {
                networks = (svcContainerCfg.networks or [ ]) ++ [ cfg.network ];
              }
              // optionalAttrs (hasEnvironmentFile && cfg.environmentFile != null) {
                environmentFiles = (svcContainerCfg.environmentFiles or [ ]) ++ [ cfg.environmentFile ];
              };

              serviceConfig =
                memorySlice (mem 0) (mem 1) (mem 2)
                // {
                  Restart = "on-failure";
                  RestartSec = restartSec;
                  TimeoutStartSec = timeoutStartSec;
                }
                // serviceConfig cfg;
            };
            homelab.persistence.paths = persistencePaths;
          }
          (extraConfig cfg)
        ]
      );
    };
}
