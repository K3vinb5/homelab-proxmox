# System-wide OpenCode configuration (/etc/opencode/opencode.json).
#
# Non-secret provider, model, agent, compaction and permission settings migrated from the
# operator's desktop config. The provider credential is a runtime reference, never a value:
# {env:NEURALWATT_API_KEY} is resolved from the service environment rendered by sops-nix.
# Desktop-only MCP servers, plugins, Electron state, session/auth databases and secret env
# files are deliberately not migrated.
{ pkgs, ... }:

let
  models = {
    clef-flash = {
      name = "Clef Flash";
      limit = {
        context = 262144;
        output = 8192;
      };
    };
    deepseek-v4-flash = {
      name = "DeepSeek V4 Flash";
      limit = {
        context = 1048576;
        output = 8192;
      };
    };
    "deepseek-v4.1-flash" = {
      name = "DeepSeek V4.1 Flash";
      limit = {
        context = 1048576;
        output = 8192;
      };
    };
    "deepseek-v4.1-flash-flex" = {
      name = "DeepSeek V4.1 Flash Flex";
      limit = {
        context = 1048576;
        output = 8192;
      };
    };
    gemma-4-31b = {
      name = "Gemma 4 31B";
      limit = {
        context = 262144;
        output = 8192;
      };
    };
    "glm-5.3" = {
      name = "GLM 5.3";
      limit = {
        context = 1048576;
        output = 8192;
      };
    };
    "glm-5.3-flash" = {
      name = "GLM-5.3 Flash";
      limit = {
        context = 1048576;
        output = 8192;
      };
    };
    "glm-5.3-flash-flex" = {
      name = "GLM-5.3 Flash Flex";
      limit = {
        context = 1048576;
        output = 8192;
      };
    };
    kimi-k3 = {
      name = "Kimi K3";
      limit = {
        context = 1048576;
        output = 8192;
      };
    };
    kimi-k3-fast = {
      name = "Kimi K3 Fast";
      limit = {
        context = 1048576;
        output = 8192;
      };
    };
    kimi-k3-flex = {
      name = "Kimi K3 Flex";
      limit = {
        context = 1048576;
        output = 8192;
      };
    };
    "mimo-v2.6-pro" = {
      name = "MiMo-V2.6-Pro";
      limit = {
        context = 1048576;
        output = 8192;
      };
    };
    "mimo-v2.6-pro-flex" = {
      name = "MiMo-V2.6-Pro Flex";
      limit = {
        context = 1048576;
        output = 8192;
      };
    };
    "qwen-3.8-27b" = {
      name = "Qwen 3.8 27B";
      limit = {
        context = 262144;
        output = 8192;
      };
    };
    qwen3-embedding-8b = {
      name = "Qwen3 Embedding 8B";
      limit.context = 8192;
    };
    "qwen3.6-35b" = {
      name = "Qwen3.6 35B";
      limit = {
        context = 262144;
        output = 8192;
      };
    };
    "qwen3.6-35b-fast" = {
      name = "Qwen3.6 35B Fast";
      limit = {
        context = 262144;
        output = 8192;
      };
    };
  };

  ask = resource: {
    action = "shell";
    inherit resource;
    effect = "ask";
  };

  permissions = [
    {
      action = "shell";
      resource = "*";
      effect = "allow";
    }
  ]
  ++ map ask [
    "git push *"
    "git commit *"
    "git pull *"
    "git merge *"
    "git rebase *"
    "git reset *"
    "git clean *"
    "git checkout *"
    "git switch *"
    "git rm *"
    "git branch -d *"
    "git branch -D *"
    "git stash drop *"
    "git stash clear *"
    "git tag -d *"
    "git worktree remove *"
    "git filter-branch *"
    "git update-ref *"
    "rm *"
    "shred *"
    "truncate *"
    "dd *"
    "mkfs *"
    "mkfs.* *"
    "fdisk *"
    "parted *"
    "wipefs *"
    "sudo *"
    "su *"
    "chmod *"
    "chown *"
    "systemctl *"
    "shutdown *"
    "reboot *"
    "halt *"
    "poweroff *"
    "crontab *"
    "pkill *"
    "killall *"
    "apt *"
    "apt-get *"
    "pacman *"
    "yay *"
    "dnf *"
    "yum *"
    "brew *"
    "docker *"
    "docker-compose *"
    "ssh *"
    "scp *"
    "rsync *"
    "npm publish *"
    "bun publish *"
    "pnpm publish *"
    "yarn publish *"
  ];

  opencodeConfig = {
    "$schema" = "https://opencode.ai/config.json";

    model = {
      providerID = "neuralwatt";
      model = "mimo-v2.6-pro";
    };

    providers = {
      neuralwatt = {
        name = "Neuralwatt";
        package = "@opencode/ai/providers/openai-compatible";
        inherit models;
        settings = {
          baseURL = "https://api.neuralwatt.com/v1";
          # Resolved from the environment at runtime. No credential is stored in the Nix store.
          apiKey = "{env:NEURALWATT_API_KEY}";
        };
      };
    };

    default_agent = "build";
    lsp = true;
    compaction.auto = false;
    # Managed policy: this host gets OpenCode from the pinned nixpkgs, never self-updates.
    update = "disable";
    inherit permissions;
  };
in
{
  environment.etc."opencode/opencode.json".source =
    (pkgs.formats.json { }).generate "opencode.json"
      opencodeConfig;
}
