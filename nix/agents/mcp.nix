# Shared plumbing and MCP/power definitions used by more than one agent
# config file. Values that are genuinely single-tool (e.g. Cursor's own
# .cursor/mcp.json server list) stay local to that tool's file instead of
# being forced in here.
{
  config,
  pkgs,
  ...
}: let
  homeDir = config.home.homeDirectory;
in rec {
  json = pkgs.formats.json {};
  yaml = pkgs.formats.yaml {};

  pnpmHome =
    if pkgs.stdenv.isDarwin
    then "${homeDir}/Library/pnpm"
    else "${homeDir}/.local/share/pnpm";

  presentationMcpDir = "${homeDir}/talks/sample-spec-driven-presentation-maker/mcp-local";

  # Linear's hosted MCP server uses OAuth 2.1 with dynamic client
  # registration. Keep the endpoint centralized; credentials stay in each
  # client's runtime auth store and never enter this public repository.
  linearMcpUrl = "https://mcp.linear.app/mcp";

  # AWS MCP Server (managed remote endpoint) reached through the local
  # SigV4 proxy. Each entry is pinned to a single AWS profile so agents
  # cannot hop to management or default credentials: the sandbox profile
  # keeps write access, the app-dev profile is read-only at the proxy.
  # Version matches the pin in agent-toolkit-for-aws's aws-core plugin.
  uvxTlsArgs = [
    "--overrides"
    (toString (pkgs.writeText "mcp-tls-overrides.txt" "certifi>=2026.10.19\n"))
    "--with"
    "certifi>=2026.10.19"
  ];
  # GUI agents can retain an older PATH after a system update.
  uvxCommand = "${pkgs.uv}/bin/uvx";
  pnpmMcpCommand = toString (pkgs.writeShellScript "pnpm-mcp" ''
    export PATH=${pkgs.nodejs_24}/bin:$PATH
    exec ${pkgs.pnpm}/bin/pnpm "$@"
  '');

  awsMcpProxyPkg = "mcp-proxy-for-aws-cli==1.7.0";
  awsMcpEndpoint = "https://aws-mcp.us-east-1.api.aws/mcp";
  awsMcpServers = {
    aws-sandbox = {
      command = uvxCommand;
      args =
        uvxTlsArgs
        ++ [
          awsMcpProxyPkg
          awsMcpEndpoint
          "--profile"
          "aws-poc-sandbox"
          "--region"
          "ap-northeast-1"
        ];
    };
    aws-app = {
      command = uvxCommand;
      args =
        uvxTlsArgs
        ++ [
          awsMcpProxyPkg
          awsMcpEndpoint
          "--profile"
          "aws-app-dev"
          "--region"
          "ap-northeast-1"
          "--read-only"
        ];
    };
  };

  taskApiServers = pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
    task_api = {
      command = "${homeDir}/bin/task-api";
      args = ["mcp"];
    };
  };

  # The browser starts on demand through stdio using an absolute store path,
  # so GUI-launched agent clients do not depend on their inherited PATH.
  obscuraMcpServers = pkgs.lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "aarch64-darwin") {
    obscura = {
      command = "${pkgs.callPackage ../pkgs/obscura.nix {}}/bin/obscura";
      args = ["mcp"];
    };
  };

  kiroCliJson = json.generate "kiro-cli.json" {
    "chat.defaultModel" = "auto";
  };

  kiroSettingsMcpJson = json.generate "kiro-settings-mcp.json" (pkgs.lib.recursiveUpdate {
    mcpServers.linear = {
      type = "http";
      url = linearMcpUrl;
    };
    mcpServers.aws-sandbox = awsMcpServers.aws-sandbox // {disabled = false;};
    mcpServers.aws-app = awsMcpServers.aws-app // {disabled = false;};
    mcpServers.spec-driven-presentation-maker = {
      type = "stdio";
      command = "uv";
      args = [
        "run"
        "--directory"
        presentationMcpDir
        "python"
        "server.py"
      ];
      disabled = false;
    };
    powers.mcpServers = {
      "power-aws-sam-awslabs.aws-serverless-mcp-server" = {
        command = uvxCommand;
        args = uvxTlsArgs ++ ["awslabs.aws-serverless-mcp-server@latest"];
        disabled = false;
        autoApprove = ["sam_init"];
      };
      "power-aws-sam-fetch" = {
        command = uvxCommand;
        args = uvxTlsArgs ++ ["mcp-server-fetch"];
        env = {};
        disabled = false;
      };
      "power-aws-observability-awslabs.cloudwatch-mcp-server" = {
        command = uvxCommand;
        args = uvxTlsArgs ++ ["awslabs.cloudwatch-mcp-server@latest"];
        env = {
          AWS_PROFILE = "default";
          AWS_REGION = "us-east-1";
          FASTMCP_LOG_LEVEL = "ERROR";
        };
        disabled = false;
      };
      "power-aws-observability-awslabs.cloudwatch-applicationsignals-mcp-server" = {
        command = uvxCommand;
        args = uvxTlsArgs ++ ["awslabs.cloudwatch-applicationsignals-mcp-server@latest"];
        env = {
          AWS_PROFILE = "default";
          AWS_REGION = "us-east-1";
          FASTMCP_LOG_LEVEL = "ERROR";
        };
        disabled = false;
      };
      "power-aws-observability-awslabs.cloudtrail-mcp-server" = {
        command = uvxCommand;
        args = uvxTlsArgs ++ ["awslabs.cloudtrail-mcp-server@latest"];
        env = {
          AWS_PROFILE = "default";
          AWS_REGION = "us-east-1";
          FASTMCP_LOG_LEVEL = "ERROR";
        };
        disabled = false;
        transportType = "stdio";
      };
      "power-aws-observability-awslabs.aws-documentation-mcp-server" = {
        command = uvxCommand;
        args = uvxTlsArgs ++ ["awslabs.aws-documentation-mcp-server@latest"];
        env.FASTMCP_LOG_LEVEL = "ERROR";
        disabled = false;
      };
      "power-iam-policy-autopilot-power-iam-policy-autopilot-mcp" = {
        command = uvxCommand;
        args =
          uvxTlsArgs
          ++ [
            "iam-policy-autopilot@latest"
            "mcp-server"
          ];
        env = {};
        disabled = false;
      };
      "power-aws-agentcore-agentcore-mcp-server" = {
        command = uvxCommand;
        args = uvxTlsArgs ++ ["awslabs.amazon-bedrock-agentcore-mcp-server@latest"];
        disabled = true;
      };
    };
  } {mcpServers = obscuraMcpServers // taskApiServers;});

  kiroCliThemeJson = json.generate "kiro-cli-theme.json" {
    responsePreset = "light";
    diffPreset = "dark";
    baseTheme = "dark";
  };

  # Kiro is permissive by default: explicit deny rules protect only
  # destructive shell operations. Deny takes precedence over the catch-all
  # allow rule. rm -rf prompts instead (ask) so routine temp-file cleanup
  # stays possible after confirmation. sudo is denied except for
  # darwin-rebuild switch and the Nix store remount repair (needed when
  # /nix is unmounted after reboot).
  kiroPermissions = yaml.generate "kiro-permissions.yaml" {
    rules = [
      {
        capability = "all";
        effect = "allow";
      }
      {
        capability = "shell";
        effect = "ask";
        match = [
          "rm -rf *"
          "rm -fr *"
          "/bin/rm -rf *"
          "/bin/rm -fr *"
        ];
      }
      {
        capability = "shell";
        effect = "deny";
        match = [
          "git reset --hard*"
          "git clean -*f*"
          "git checkout -- *"
          "git restore *"
          "git branch -D *"
          "git push *--force*"
          "git push -f*"
        ];
      }
      {
        capability = "shell";
        effect = "deny";
        match = ["sudo *"];
        exclude = [
          "sudo darwin-rebuild switch --flake /Users/adachi/.config/nix-darwin#macbook"
          "sudo /Users/adachi/.config/nix-darwin/home/bin/nix-store-repair.sh"
          "sudo /Users/adachi/bin/nix-store-repair"
          "sudo /bin/bash /Users/adachi/.config/nix-darwin/home/bin/nix-store-repair.sh"
          "sudo /bin/bash /Users/adachi/bin/nix-store-repair"
          "sudo /usr/local/bin/determinate-nixd init"
        ];
      }
    ];
  };
}
