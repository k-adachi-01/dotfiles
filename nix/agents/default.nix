# Entry point for AI agent config. Each tool has its own file; shared
# infrastructure lives in lib.nix (class A merge helper) and mcp.nix
# (shared MCP/power definitions). See docs/management-policy.md for the
# class A/B/C model this is built around and AGENTS.md for the source map.
{
  config,
  lib,
  pkgs,
  dotfilesRepo ? "${config.home.homeDirectory}/.config/nix-darwin",
  enableAgentSkills ? true,
  ...
}: let
  mkLink = path: config.lib.file.mkOutOfStoreSymlink "${dotfilesRepo}/${path}";
in {
  options.dotfilesAgents.classAMerges = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [];
    internal = true;
    description = ''
      One shell snippet per class A (declare + merge) file, each of which
      prints what the next `switch` would change plus any live keys not
      declared in Nix. Every tool file (codex.nix, claude.nix, cursor.nix,
      kiro.nix, devin.nix, agy.nix) appends to this list via
      nix/agents/lib.nix's mkDiffCommand. Aggregated into
      ~/.local/bin/agents-diff.
    '';
  };

  imports = [
    ./codex.nix
    ./claude.nix
    ./cursor.nix
    ./kiro.nix
    ./devin.nix
    ./agy.nix
    ./pi.nix
  ];

  config = lib.mkMerge [
    {
      home.file =
        {
          # Class B: agents.md target reads this but never writes to it, so an
          # out-of-store symlink (edit the repo, no switch needed) is safe. This
          # must match every other class B AGENTS.md/CLAUDE.md symlink below (see
          # nix/agents/{claude,codex,cursor}.nix) — a plain Nix path here would
          # silently degrade to a store copy that only updates on switch, which is
          # exactly the seed-only drift this model exists to avoid.
          ".agents/AGENTS.md".source = mkLink "home/ai/AGENTS.md";

          ".local/bin/agents-diff" = {
            executable = true;
            text = ''
              #!/usr/bin/env bash
              # Shows, for every class A (declare + merge) file across all AI
              # agent tools, what the next switch would change and which live
              # keys are app-owned (not declared in Nix, so never touched by
              # the merge). Read-only: never writes to any live file. See
              # docs/management-policy.md section 4 for the promotion workflow.
              set -uo pipefail

              ${lib.concatStringsSep "\n" config.dotfilesAgents.classAMerges}
              exit 0
            '';
          };
        }
        // lib.optionalAttrs enableAgentSkills {
          ".local/bin/skills-push" = {
            executable = true;
            text = ''
              #!/usr/bin/env bash
              set -euo pipefail

              skills_dir="$HOME/agent-skills"
              dotfiles_dir="${dotfilesRepo}"

              if [ ! -d "$skills_dir/.git" ]; then
                echo "skills-push: $skills_dir is not a git checkout" >&2
                exit 1
              fi

              echo "==> git status in $skills_dir"
              git -C "$skills_dir" status --short --branch

              if [ -n "$(git -C "$skills_dir" status --porcelain)" ]; then
                git -C "$skills_dir" add -A
                if [ $# -gt 0 ]; then
                  git -C "$skills_dir" commit -m "$*"
                else
                  git -C "$skills_dir" commit
                fi
              else
                echo "skills-push: no local changes to commit"
              fi

              echo "==> pushing $skills_dir"
              git -C "$skills_dir" push origin HEAD

              echo "==> refreshing agent-skills narHash in flake.lock"
              nix flake update agent-skills --flake "$dotfiles_dir"

              echo "==> sudo darwin-rebuild switch"
              sudo darwin-rebuild switch --flake "$dotfiles_dir#macbook"

              echo "==> verifying activated skill paths"
              for target in "$HOME/.claude/skills" "$HOME/.cursor/skills" "$HOME/.agents/skills"; do
                if [ -e "$target" ]; then
                  echo "$target -> $(readlink -f "$target" 2>/dev/null || echo "(not a symlink)")"
                fi
              done
              for target in "$HOME/.codex/skills" "$HOME/.kiro/skills" "$HOME/.gemini/config/skills"; do
                if [ -d "$target" ]; then
                  echo "$target: $(find -L "$target" -maxdepth 1 -mindepth 1 -type d | wc -l | tr -d ' ') skill dirs present"
                fi
              done
            '';
          };
        };
    }
    (lib.optionalAttrs enableAgentSkills {
      # Before the marker-based installer, older versions produced real
      # directories containing only links into agent-skills-source stores.
      # Preserve those trees and let the new installer claim fresh paths.
      # Mixed/user-managed trees are left untouched for its safety check.
      home.activation.migrateLegacyAgentSkills = lib.hm.dag.entryBetween ["agent-skills"] ["writeBoundary"] ''
        ${pkgs.python3}/bin/python ${./migrate-legacy-skills.py} \
          "$HOME/.agents/skills" \
          "$HOME/.claude/skills" \
          "$HOME/.cursor/skills" \
          "$HOME/.gemini/config/skills"
      '';

      programs.agent-skills = {
        enable = true;
        sources.personal = {
          input = "agent-skills";
          filter.maxDepth = 1;
        };
        # AWS official toolkit skills. subdir points at core-skills so
        # discovered ids stay flat (nested relative paths become nested
        # ids). Widen coverage with more subdir sources under
        # skills/specialized-skills/* when needed.
        sources.aws-toolkit = {
          input = "aws-agent-toolkit";
          subdir = "skills/core-skills";
        };
        # Third-party skill: turns terminal output into styled HTML pages.
        # plugins/ is the catalog root (plugins/visual-explainer/SKILL.md);
        # the repo's skills/visual-explainer symlink is intentionally not
        # used so the bundle never depends on cross-dir links.
        sources.visual-explainer = {
          input = "visual-explainer";
          subdir = "plugins";
        };
        skills.enableAll = ["personal" "aws-toolkit" "visual-explainer"];
        # Devin CLI discovers this shared user catalog natively; no separate
        # Devin mirror or tool-specific synchronization is needed.
        targets.agents.enable = true;
        targets.claude.enable = true;
        targets.codex.enable = false;
        targets.cursor.enable = true;
        # Antigravity (App / CLI / IDE / ACP) shares global skills from
        # ~/.gemini/config/skills. Override the module's built-in
        # `antigravity` target (which defaults to the legacy IDE path
        # ~/.gemini/antigravity/skills) so every Antigravity surface reads
        # the same catalog; T3 Code's isolated ACP provider dirs inherit it
        # via symlink in agy.nix.
        targets.antigravity = {
          dest = "$HOME/.gemini/config/skills";
          enable = true;
        };
        targets.kiro = {
          dest = "$HOME/.kiro/skills";
          enable = false;
          systems = [];
        };
      };
    })
  ];
}
