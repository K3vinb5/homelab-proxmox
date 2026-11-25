# T3 Code headless service and its non-secret managed policy.
#
# Only the full `agent-dev` configuration imports this module: it depends on a sops-nix
# secret, so it must not be part of the first-boot image.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  t3Home = "/home/agent/.t3";
  t3Port = 3773;

  # Exact model id reported by the pinned opencode for the migrated provider config.
  t3Model = "neuralwatt/mimo-v2.6-pro";

  # Readable by every user on the machine: no credential may appear here.
  policy = {
    schemaVersion = 1;
    organization = "homelab-proxmox";

    settings = {
      # Whole provider instance, locked: T3 spawns OpenCode itself from the pinned package.
      # serverUrl is omitted so the driver spawns a server instead of attaching to one.
      "providerInstances.opencode" = {
        value = {
          driver = "opencode";
          enabled = true;
          config = {
            enabled = true;
            binaryPath = "/run/current-system/sw/bin/opencode";
          };
        };
        locked = true;
      };

      "defaultModelSelection" = {
        value = {
          instanceId = "opencode";
          model = t3Model;
        };
        locked = true;
      };
    };

    limits = {
      clients = [
        "desktop"
        "local-browser"
      ];

      updates = {
        mode = "off";
        allowNightly = false;
      };

      providers = {
        allowedDrivers = [ "opencode" ];
        instances.opencode = {
          locked = true;
          # Non-secret environment pointer only; the credential arrives from the
          # sops-nix template as the service environment.
          environment = [
            {
              name = "OPENCODE_CONFIG";
              value = "/etc/opencode/opencode.json";
            }
          ];
        };
      };
    };
  };
in
{
  sops = {
    defaultSopsFile = ../../secrets/agent-dev.yaml;
    defaultSopsFormat = "yaml";

    # Installed by tools/bootstrap-agent-dev.sh over SSH stdin before the first switch.
    age.keyFile = "/var/lib/sops-nix/key.txt";

    secrets.neuralwatt_api_key = { };

    templates."t3-env" = {
      content = ''
        NEURALWATT_API_KEY=${config.sops.placeholder.neuralwatt_api_key}
      '';
      restartUnits = [ "t3code.service" ];
    };
  };

  environment.etc."t3code/policy.json".source =
    (pkgs.formats.json { }).generate "t3code-policy.json"
      policy;

  systemd.services.t3code = {
    description = "T3 Code headless server (loopback only)";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];

    # The OpenCode driver is spawned from the pinned package, which must be on PATH.
    path = with pkgs; [
      opencode
      t3code
      git
      coreutils
    ];

    environment = {
      HOME = "/home/agent";
      T3CODE_HOME = t3Home;
      T3CODE_HOST = "127.0.0.1";
      T3CODE_PORT = toString t3Port;
    };

    serviceConfig = {
      Type = "simple";
      User = "agent";
      Group = "users";
      WorkingDirectory = "/home/agent";
      # Rendered at activation by sops-nix outside the Nix store.
      EnvironmentFile = config.sops.templates."t3-env".path;
      ExecStart = "${pkgs.t3code}/bin/t3 serve --host 127.0.0.1 --port ${toString t3Port} --base-dir ${t3Home}";
      Restart = "always";
      RestartSec = 2;
      NoNewPrivileges = true;
    };
  };
}
