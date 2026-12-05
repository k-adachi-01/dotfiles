# Antigravity (agy / App / IDE / ACP): class A permissions on
# ~/.gemini/antigravity-cli/settings.json and class A global MCP servers on
# ~/.gemini/config/mcp_config.json. Shared skills are delivered to
# ~/.gemini/config/skills by programs.agent-skills in default.nix.
#
# Rule syntax is `action(target)` (command/read_file/write_file/read_url/
# execute_url/mcp), evaluated deny > ask > allow. `command` rules match
# word-prefixes literally; `regex:` evaluates each whitespace-separated
# token as an anchored regular expression.
{
  config,
  lib,
  pkgs,
  enableAgentSkills ? true,
  ...
}: let
  agentsLib = import ./lib.nix {inherit pkgs;};
  shared = import ./mcp.nix {inherit config pkgs;};
  backupDir = "$HOME/.gemini/antigravity-cli/backups";
  settingsEntry = {
    format = "json";
    # Mirrors the shared Kiro/Devin stance: permissive base plus explicit
    # guardrails for destructive operations. deny beats ask beats allow,
    # so command(*) cannot unlock anything listed below.
    value.permissions = {
      allow = [
        "command(*)"
        "read_url(*)"
        "mcp(*)"
      ];
      deny =
        [
          "command(git reset --hard)"
          "command(git checkout --)"
          "command(git restore)"
          "command(git branch -D)"
        ]
        ++ [
          # Flag clusters and flags appearing after remote/branch
          # arguments need regex rules; plain prefixes only see the
          # leading tokens.
          "command(regex:git clean -\\S*f\\S*)"
          "command(regex:git clean \\S+ -\\S*f\\S*)"
          "command(regex:git branch -\\S*D\\S*)"
          "command(regex:git push (--force.*|-f.*))"
          "command(regex:git push \\S+ (--force.*|-f.*))"
          "command(regex:git push \\S+ \\S+ (--force.*|-f.*))"
        ];
      # rm -rf/-fr asks rather than denies so routine temp-file cleanup
      # can proceed after confirmation. sudo is ask (not deny like Kiro)
      # because agy rules have no exclusion field and Go regex lacks
      # lookahead — sudo darwin-rebuild switch and nix-store-repair stay
      # reachable after a prompt. git -C/-c global options can precede a
      # denied subcommand, so those forms ask rather than claiming full
      # isolation.
      ask =
        [
          "command(rm -rf)"
          "command(rm -fr)"
          "command(/bin/rm -rf)"
          "command(/bin/rm -fr)"
          "command(sudo)"
          "command(/usr/bin/sudo)"
        ]
        ++ [
          "command(git -C)"
          "command(git -c)"
        ];
    };
    dest = "$HOME/.gemini/antigravity-cli/settings.json";
    label = "agy-settings";
  };
  # Global MCP config shared across Antigravity surfaces (CLI, App, IDE).
  # Only mcpServers.linear is declared so locally added servers
  # (e.g. reason-network, gemini-notebook) and per-server toggles survive.
  mcpEntry = {
    format = "json";
    value.mcpServers.linear = {
      serverUrl = shared.linearMcpUrl;
    };
    dest = "$HOME/.gemini/config/mcp_config.json";
    label = "agy-mcp";
  };
in {
  dotfilesAgents.classAMerges = map agentsLib.mkDiffCommand [settingsEntry mcpEntry];

  # Only permissions is declared: trustedWorkspaces, allowNonWorkspaceAccess,
  # colorScheme and other app-owned keys survive. These arrays are replaced
  # wholesale on switch; rules added via /permissions must be promoted here
  # to persist.
  home.activation.mergeAgySettings = lib.hm.dag.entryAfter ["writeBoundary"] (
    agentsLib.mkMergeActivation (settingsEntry // {inherit backupDir;})
  );
  home.activation.mergeAgyMcp = lib.hm.dag.entryAfter ["writeBoundary"] (
    agentsLib.mkMergeActivation (mcpEntry // {inherit backupDir;})
  );
  # T3 Code runs `antigravity acp` with an isolated `--gemini-dir` under
  # ~/.t3/userdata/providers/antigravity/<instance-hash>/ and
  # `--app-data-dir antigravity-acp`. Mirror how T3 Code already symlinks
  # `antigravity-cli/skills` by linking the shared global MCP config and
  # CLI OAuth token store into every existing T3 Code Antigravity provider
  # directory so MCP servers (including Linear) and OAuth state are reused
  # without hardcoding machine-specific instance IDs in this public repo.
  home.activation.linkT3AntigravityMcp = lib.hm.dag.entryAfter ["mergeAgyMcp"] ''
    t3_ag_root="$HOME/.t3/userdata/providers/antigravity"
    shared_mcp="$HOME/.gemini/config/mcp_config.json"
    shared_tokens="$HOME/.gemini/antigravity-cli/mcp_oauth_tokens.json"
    backup_dir="${backupDir}"

    if [ -d "$t3_ag_root" ]; then
      for provider_dir in "$t3_ag_root"/*; do
        [ -d "$provider_dir" ] || continue

        if [ -d "$provider_dir/config" ] || [ -d "$provider_dir/antigravity-acp" ]; then
          mkdir -p "$provider_dir/config"
          dest_mcp="$provider_dir/config/mcp_config.json"
          if [ ! -L "$dest_mcp" ] || [ "$(readlink "$dest_mcp")" != "$shared_mcp" ]; then
            if [ -f "$dest_mcp" ] && [ ! -L "$dest_mcp" ] && [ -s "$dest_mcp" ]; then
              mkdir -p "$backup_dir"
              cp -a "$dest_mcp" "$backup_dir/t3-mcp_config.json.$(date +%Y%m%d%H%M%S)"
            fi
            ln -sfn "$shared_mcp" "$dest_mcp"
          fi
        fi

        if [ -d "$provider_dir/antigravity-acp" ]; then
          mkdir -p "$(dirname "$shared_tokens")"
          dest_tokens="$provider_dir/antigravity-acp/mcp_oauth_tokens.json"
          if [ ! -L "$dest_tokens" ] || [ "$(readlink "$dest_tokens")" != "$shared_tokens" ]; then
            # If antigravity-acp replaced the symlink via atomic rename on
            # token refresh, promote the newer token file back before relinking.
            if [ -f "$dest_tokens" ] && [ ! -L "$dest_tokens" ] && [ -s "$dest_tokens" ]; then
              if [ ! -f "$shared_tokens" ] || [ "$dest_tokens" -nt "$shared_tokens" ]; then
                mv "$dest_tokens" "$shared_tokens"
                chmod 0600 "$shared_tokens"
              fi
            fi
            ln -sfn "$shared_tokens" "$dest_tokens"
          fi
        fi
      done
    fi
  '';
  # Antigravity (App / CLI / IDE / ACP) reads personal skills from
  # <gemini-dir>/config/skills. Remove the deprecated agent-skills-nix
  # managed ~/.gemini/antigravity-cli/skills directory (which only agy
  # reads and would shadow ~/.gemini/config/skills with stale entries),
  # and link ~/.gemini/config/skills into every T3 Code Antigravity ACP
  # provider directory (whose --gemini-dir is isolated and --app-data-dir
  # is antigravity-acp, so T3 Code's antigravity-cli/skills link is ignored).
  home.activation.linkT3AntigravitySkills = lib.mkIf enableAgentSkills (
    lib.hm.dag.entryAfter ["agent-skills"] ''
      shared_skills="$HOME/.gemini/config/skills"
      legacy_cli_skills="$HOME/.gemini/antigravity-cli/skills"
      t3_ag_root="$HOME/.t3/userdata/providers/antigravity"
      backup_dir="${backupDir}"

      if [ -d "$shared_skills" ]; then
        if [ -d "$legacy_cli_skills" ] && [ ! -L "$legacy_cli_skills" ] && [ -f "$legacy_cli_skills/.agent-skills-managed.json" ]; then
          rm -rf "$legacy_cli_skills"
        fi

        if [ -d "$t3_ag_root" ]; then
          for provider_dir in "$t3_ag_root"/*; do
            [ -d "$provider_dir" ] || continue

            if [ -d "$provider_dir/config" ] || [ -d "$provider_dir/antigravity-acp" ]; then
              mkdir -p "$provider_dir/config"
              dest_skills="$provider_dir/config/skills"
              if [ ! -L "$dest_skills" ] || [ "$(readlink "$dest_skills")" != "$shared_skills" ]; then
                if [ -e "$dest_skills" ] && [ ! -L "$dest_skills" ]; then
                  mkdir -p "$backup_dir"
                  mv "$dest_skills" "$backup_dir/t3-skills.$(date +%Y%m%d%H%M%S)"
                fi
                ln -sfn "$shared_skills" "$dest_skills"
              fi
            fi
          done
        fi
      fi
    ''
  );
}
