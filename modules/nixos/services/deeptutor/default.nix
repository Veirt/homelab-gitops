{ config, lib, ... }:
(import ../../../../lib { inherit lib; }).mkQuadletService {
  attrName = "deeptutor";
  description = "DeepTutor learning workspace";
  documentation = "https://github.com/HKUDS/DeepTutor";
  enableDescription = "the DeepTutor Podman Quadlet";
  image = "ghcr.io/hkuds/deeptutor:1.7.4";
  listenAddressDescription = "Host address on which the DeepTutor frontend publishes port 3782.";
  requiresMountsFor = [ "/var/lib/deeptutor/data" ];
  memory = {
    high = "768M";
    max = "1280M";
    swap = "512M";
  };
  timeoutStartSec = 180;
  persistencePaths = [ "/var/lib/deeptutor" ];
  containerConfig = cfg: {
    pull = "missing";
    readOnly = true;
    volumes = [
      "/var/lib/deeptutor/data:/app/data"
      "/var/lib/deeptutor/data/user/workspace:/workspace"
    ];
    environments = {
      TZ = "UTC";
      DEEPTUTOR_WORKSPACE_ROOT = "/workspace";
      DEEPTUTOR_WORKSPACE_ALLOWED_ROOTS = "/workspace";
      MALLOC_ARENA_MAX = "2";
      NODE_OPTIONS = "--max-old-space-size=384";
    };
    tmpfses = [
      "/tmp:size=512m,mode=1777"
      "/run:size=32m,mode=0755"
      "/var/run:size=8m,mode=0755"
      "/var/log:size=64m,mode=0755"
      "/root:size=16m,mode=0700"
      "/home:size=16m,mode=0755"
    ];
    publishPorts = [ "${cfg.listenAddress}:3782:3782" ];
    healthCmd = "curl -fsS http://localhost:8001/health/ready";
    healthInterval = "120s";
    healthTimeout = "10s";
    healthRetries = 3;
    healthStartPeriod = "60s";
  };
} { inherit config; }
