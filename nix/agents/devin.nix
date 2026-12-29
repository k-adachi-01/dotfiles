# Devin CLI: class A permissions; shared skills are discovered through
# ~/.agents/skills, managed by programs.agent-skills in default.nix.
{
  config,
  lib,
  pkgs,
  ...
}: let
  agentsLib = import ./lib.nix {inherit pkgs;};
  shared = import ./mcp.nix {inherit config pkgs;};
  configEntry = {
    format = "json";
    value = {
      permissions = {
        allow = [
          "Read(/**)"
          "Write(**)"
          "Fetch(https://*/*)"
          "Fetch(http://*/*)"
          "exec"
          "mcp__*"
        ];
        # Exec scopes are command prefixes, not Kiro's shell globs. Cover
        # common destructive invocations explicitly; ask for every push to
        # catch force flags appearing after the remote/branch arguments.
        deny = lib.concatMap (git:
          map (command: "Exec(${git} ${command})") [
            "reset --hard"
            "clean"
            "checkout --"
            "restore"
            "branch -D"
            "push --force"
            "push --force-with-lease"
            "push -f"
          ]) ["git" "/usr/bin/git"];
        # ask beats allow, so a broad sudo ask cannot have allow exceptions.
        # Git global options can precede a destructive subcommand; keep
        # those forms subject to review rather than claiming full isolation.
        # rm -rf/-fr asks rather than denies so routine temp-file cleanup
        # can proceed after confirmation.
        ask =
          [
            "Exec(sudo)"
            "Exec(/usr/bin/sudo)"
            "Exec(rm -rf)"
            "Exec(rm -fr)"
            "Exec(/bin/rm -rf)"
            "Exec(/bin/rm -fr)"
          ]
          ++ lib.concatMap (git:
            map (command: "Exec(${git} ${command})") [
              "push"
              "-C"
              "-c"
            ]) ["git" "/usr/bin/git"];
      };
      # Record HEAD at prompt submission; only new commits trigger Stop.
      hooks.UserPromptSubmit = [
        {
          hooks = [
            {
              type = "command";
              command = "bash \"$HOME/bin/agent-task-finish-guard\" begin";
              timeout = 10;
            }
          ];
        }
      ];
      hooks.Stop = [
        {
          matcher = "";
          hooks = [
            {
              type = "command";
              command = "bash \"$HOME/bin/agent-task-finish-guard\"";
              timeout = 30;
            }
          ];
        }
      ];
    };
    dest = "$HOME/.config/devin/config.json";
    label = "devin-config";
  };
  # Since Devin CLI v3000.3 MCP servers live in a dedicated file; entries
  # left in config.json are migrated here by the app on startup anyway.
  mcpEntry = {
    format = "json";
    value.mcpServers =
      {
        linear = {
          url = shared.linearMcpUrl;
          transport = "http";
        };
      }
      // shared.awsMcpServers
      // shared.obscuraMcpServers;
    dest = "$HOME/.config/devin/mcp_config.json";
    label = "devin-mcp";
  };
  desktopAgents = [
    {
      id = "local-codex";
      name = "Codex";
      version = "2.2.2";
      command = "${config.home.homeDirectory}/.local/bin/codex-acp";
      args = [];
    }
    {
      id = "local-pi";
      name = "Pi";
      version = "0.0.34";
      command = "${config.home.homeDirectory}/.local/bin/pi-acp";
      args = [];
    }
    {
      id = "local-antigravity";
      name = "Antigravity";
      version = "1.5.13";
      command = "/run/current-system/sw/bin/agy";
      args = ["acp"];
    }
    {
      id = "local-kiro";
      name = "Kiro CLI";
      version = "3.7.0";
      command = "${config.home.homeDirectory}/.local/bin/kiro-cli";
      args = ["acp"];
    }
  ];
  desktopRegistry = {
    format = "json";
    value = {
      version = "1.0.0";
      extensions = [];
      agents =
        map ({
          id,
          name,
          version,
          command,
          args,
        }: {
          inherit id name version;
          description = "${name} via the locally installed ACP agent";
          distribution.binary.darwin-aarch64 = {
            archive = "";
            cmd = command;
            inherit args;
            env =
              {
                PATH = "${config.home.homeDirectory}/.local/bin:/etc/profiles/per-user/${config.home.username}/bin:/run/current-system/sw/bin:/usr/bin:/bin:/usr/sbin:/sbin";
              }
              // lib.optionalAttrs (id == "local-codex") {
                CODEX_PATH = "/run/current-system/sw/bin/codex";
              };
          };
        })
        desktopAgents;
    };
    dest = "$HOME/.windsurf/acp/registry.json";
    label = "devin-desktop-registry";
  };
  desktopSettings = {
    format = "jsonc";
    value."devin.acp.enabledAgents" = builtins.listToAttrs (map (agent: lib.nameValuePair agent.id true) desktopAgents);
    dest = "$HOME/Library/Application Support/Devin/User/settings.json";
    label = "devin-desktop-settings";
  };
  desktopEntries = lib.optionals (pkgs.stdenv.hostPlatform.isDarwin && pkgs.stdenv.hostPlatform.isAarch64) [desktopRegistry desktopSettings];
in {
  dotfilesAgents.classAMerges = map agentsLib.mkDiffCommand ([configEntry mcpEntry] ++ desktopEntries);

  home.activation.mergeDevinDesktopAcp = lib.mkIf (desktopEntries != []) (lib.hm.dag.entryAfter ["writeBoundary"] (
    lib.concatMapStringsSep "\n" (entry: agentsLib.mkMergeActivation (entry // {backupDir = "$HOME/.config/devin/backups";})) desktopEntries
  ));

  # Only allow/deny/ask are declared: org_id, setup state, model, theme,
  # version and other app-owned keys survive. These arrays are replaced
  # wholesale on switch; promote durable rules into this declaration.
  home.activation.mergeDevinConfig = lib.hm.dag.entryAfter ["writeBoundary"] (
    agentsLib.mkMergeActivation (configEntry // {backupDir = "$HOME/.config/devin/backups";})
  );
  home.activation.mergeDevinMcp = lib.hm.dag.entryAfter ["writeBoundary"] (
    agentsLib.mkMergeActivation (mcpEntry // {backupDir = "$HOME/.config/devin/backups";})
  );
}
