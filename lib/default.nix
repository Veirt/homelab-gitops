{ lib }:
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
  memorySlice =
    {
      high,
      max,
      swap,
    }:
    {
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
      listenAddressDescription ? "Host address on which ${unitName} listens.",
      portDefault ? null,
      portDescription ? "Port published for ${unitName}.",
      hasNetwork ? false,
      networkDescription ? "Optional Podman Quadlet network unit for ${unitName}.",
      hasEnvironmentFile ? false,
      environmentFileDescription ? "Optional environment file passed to the ${unitName} container.",
      goMemLimitDefault ? null,
      goMemLimitDescription ? "Go soft memory limit (GOMEMLIMIT) for ${unitName}.",
      extraOptions ? { },
      requiresMountsFor ? [ ],
      memory,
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
    in
    {
      options.homelab.services.${attrName} = {
        enable = lib.mkEnableOption enableDescription;
        listenAddress = lib.mkOption {
          type = lib.types.str;
          default = listenAddressDefault;
          description = listenAddressDescription;
        };
      }
      // lib.optionalAttrs (portDefault != null) {
        port = lib.mkOption {
          type = lib.types.port;
          default = portDefault;
          description = portDescription;
        };
      }
      // lib.optionalAttrs hasNetwork {
        network = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = networkDescription;
        };
      }
      // lib.optionalAttrs hasEnvironmentFile {
        environmentFile = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = environmentFileDescription;
        };
      }
      // lib.optionalAttrs (goMemLimitDefault != null) {
        goMemLimit = lib.mkOption {
          type = lib.types.str;
          default = goMemLimitDefault;
          description = goMemLimitDescription;
        };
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
              // lib.optionalAttrs (documentation != null) { Documentation = documentation; }
              // lib.optionalAttrs (requiresMountsFor != [ ]) { RequiresMountsFor = requiresMountsFor; }
              // (unitConfig cfg);

              containerConfig = {
                inherit image;
                name = unitName;
                user = "1000:1000";
                logDriver = "journald";
              }
              // svcContainerCfg
              // lib.optionalAttrs (hasNetwork && cfg.network != null) {
                networks = (svcContainerCfg.networks or [ ]) ++ [ cfg.network ];
              }
              // lib.optionalAttrs (hasEnvironmentFile && cfg.environmentFile != null) {
                environmentFiles = (svcContainerCfg.environmentFiles or [ ]) ++ [ cfg.environmentFile ];
              };

              serviceConfig =
                memorySlice memory
                // {
                  Restart = "on-failure";
                  RestartSec = restartSec;
                  TimeoutStartSec = timeoutStartSec;
                }
                // (serviceConfig cfg);
            };

            homelab.persistence.paths = persistencePaths;
          }
          (extraConfig cfg)
        ]
      );
    };
}
