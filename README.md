# dotfiles

Personal macOS/NixOS/WSL development environment managed with Nix.

[AI コーディング向けの macOS 設定と掃除手順](home/macos-ai/README.md)

This repository used to be a chezmoi source tree. The target state is now:

- `nix-darwin` manages macOS system settings.
- `nix-darwin` installs shared CLI tools from `nix/packages.nix`.
- `home-manager` can also build the shared Linux user profile as `.#homeConfigurations.adachi@nixos`.
- `home-manager` manages user dotfiles, shell, git, editor, and AI-agent config.
- Homebrew is limited to GUI casks.
- `mise` is temporary and will be removed after active projects move to project-local `flake.nix`.
- Agent skills are consumed from a local checkout (`path:/Users/adachi/agent-skills` flake input). See [`docs/management-policy.md`](docs/management-policy.md) for details.

## Managed Files

| Path | Description |
|---|---|
| `flake.nix` | macOS flake entrypoint |
| `AGENTS.md` | guide for AI agents editing this repository (not the global AI config) |
| `nix/` | nix-darwin and home-manager modules |
| `nix/agents/` | Claude Code / Codex / Cursor / Kiro / Devin / MCP configuration (see below) |
| `home/` | source files installed by home-manager |
| `home/agents/` | class B asset sources (Codex/Claude/Cursor scripts and config, Kiro powers) installed by home-manager |
| `home/editors/` | editor extension manifests derived from Windows |
| `windows/` | Windows-only fallback settings kept for handoff |
| `docs/management-policy.md` | classification policy for Nix-managed / app-managed / local / secret files |
| `docs/macos-nix-migration.md` | migration runbook |
| `docs/nix-store-recovery.md` | recover an unmounted `/nix` volume after reboot |
| `docs/nix-management-inventory.md` | detailed inventory of remaining Nix candidates and intentional exclusions |
| `docs/nix-migration-plan.md` | phased migration plan with per-step verification (companion to the inventory) |
| `docs/nix-migration-audit.md` | migration audit log (phase 0–2 findings) |
| `docs/web-search-routing.md` | Pi web search routing: local RustXNG first, OpenAI fallback (setup, verification, updates) |
| `.gitleaks.toml` | secret-scanning config (extends gitleaks defaults, allowlists Nix SRI hashes) |
| `statix.toml` | statix lint config for this repo |
| `.github/workflows/ci.yml` | CI: lint (alejandra/statix/deadnix) + secret scan (gitleaks) on push/PR |

## Japanese writing checks

`textlint-ai-ja` checks Markdown and plain text with
[`textlint-rule-preset-ai-words-ja`](https://github.com/p1ass/textlint-rule-preset-ai-words-ja).
The CLI and dependencies are pinned in `nix/pkgs/textlint-ai-ja/` and installed
through `nix/packages.nix` on macOS and NixOS. It uses its bundled configuration
from any working directory, independently of a project's `.textlintrc`.

```bash
textlint-ai-ja article.md
textlint-ai-ja notes.txt
printf '%s\n' '文章をここに書く。' | textlint-ai-ja --stdin --stdin-filename draft.md
```

The preset's default rules are used: `no-ai-words` is enabled and
`no-short-topic-comma` is disabled. Findings exit with status 1. Review each
finding in context; the preset also flags words used in ordinary technical prose.
To customize the shared defaults, edit `nix/pkgs/textlint-ai-ja/textlintrc.json`
and rebuild. To update dependencies, edit `package.json`, regenerate the lockfile
with `pnpm install --lockfile-only --ignore-scripts`, and update the `pnpmDeps`
hash in `default.nix` after a build.

## AI Agent Configuration

`nix/agents/` is the single source of truth for Claude Code, Codex, Cursor, Kiro, and Devin user-level configuration (one file per tool, plus `lib.nix` for the merge helper and `mcp.nix` for shared definitions).
`nix/editors.nix` manages VS Code, Cursor, Antigravity, and Antigravity IDE user settings on macOS.

All five tools now share one management mechanism: class A files are deep-merged into the live file on every switch (declared keys always win, app-written keys the repo doesn't declare are preserved), and class B files are out-of-store symlinks to `home/agents/*` (edit the repo, no switch needed). The full classification and rationale are documented in [`docs/management-policy.md`](docs/management-policy.md). `~/.local/bin/agents-diff` shows, read-only, what the next switch would change per class A file and which live keys aren't declared in Nix yet (promotion candidates). The same class A merge mechanism is also used for the editor GUI `settings.json` files below (`nix/editors.nix`), so `agents-diff` covers those too.

Managed by Nix:

- `~/.agents/AGENTS.md`
- `~/.agents/skills` (dynamically populated from the enabled Agent Skills catalog; Devin CLI reads this shared catalog natively)
- `~/.config/devin/config.json` (`permissions.allow`/`deny`/`ask`, deep-merged on every switch; each array is replaced wholesale)
- `~/.gemini/antigravity-cli/settings.json` (`permissions.allow`/`deny`/`ask`, deep-merged on every switch; each array is replaced wholesale)
- `~/.gemini/config/mcp_config.json` (Antigravity global MCP servers such as `linear`, deep-merged on every switch; locally added servers are preserved, and T3 Code's Antigravity ACP provider directories inherit `mcp_config.json`, `~/.gemini/config/skills`, and `~/.gemini/antigravity-cli/mcp_oauth_tokens.json` via symlinks)
- `~/.gemini/config/skills` (shared Antigravity App / CLI / IDE / ACP global skills catalog, symlinked into T3 Code's Antigravity ACP provider directories on switch)
- `~/.claude/AGENTS.md` (out-of-store symlink)
- `~/.claude/CLAUDE.md` (out-of-store symlink)
- `~/.claude/skills` (same dynamic catalog as above)
- `~/.claude/settings.json` (deep-merged on every switch)
- `~/.claude/keybindings.json` (deep-merged on every switch)
- `~/.claude/.mcp.json` (deep-merged on every switch)
- `~/.claude/statusline.py` (out-of-store symlink to `home/agents/claude/statusline.py`)
- `~/.claude/notify-done.sh` (out-of-store symlink to `home/agents/claude/notify-done.sh`)
- `~/.codex/AGENTS.md` (out-of-store symlink to `home/ai/AGENTS.md`: edit the repo file, no switch needed)
- `~/.codex/config.toml` (deep-merged on every switch: declared keys in `home/agents/codex/config.toml` always win, keys Codex wrote itself like `[projects.*]` are preserved; see `docs/management-policy.md`)
- `~/.codex/gemini.config.toml` (out-of-store symlink)
- `~/.codex/bedrock.config.toml` (out-of-store symlink)
- `~/.codex/deepseek.config.toml` (out-of-store symlink)
- `~/.codex/keybindings.json` (out-of-store symlink)
- `~/.codex/rules/default.rules` (out-of-store symlink)
- `~/.codex/notify.sh` (out-of-store symlink)
- `~/.codex/skills/*` (always re-synced on switch, dynamic catalog)
- `~/.cursor/AGENTS.md` (out-of-store symlink)
- `~/.cursor/skills` (dynamic catalog)
- `~/.cursor/cli-config.json` (deep-merged on every switch: Cursor's own runtime state like `hasChangedDefaultModel`/`selectedModel` is preserved)
- `~/.cursor/mcp.json` (deep-merged on every switch)
- `~/.cursor/statusline.sh` (out-of-store symlink to `home/agents/cursor/statusline.sh`)
- `~/.kiro/settings/cli.json`, `settings/mcp.json`, `settings/kiro_cli_theme.json`, `settings/permissions.yaml` (deep-merged on every switch; `permissions.yaml` allows all capabilities except explicitly denied destructive shell operations)
- `~/.kiro/skills/` (always re-synced on switch, dynamic catalog)
- `~/.kiro/powers/**` (Agent Plugins package files such as `plugin.json`, `mcp.json`, `skills/**`, and `dev.kiro/steering/**` are out-of-store symlinks to `home/agents/kiro/powers/`; the `powers/` directories stay real so Kiro can maintain its own runtime state)
- `~/.kiro/powers.json` and `~/.kiro/powers.mcp.json` (Kiro-owned Power registration/runtime state; not managed by Nix or Git)

Power package contents are managed in this repository, but installation and activation are owned by Kiro. Import a local Power from its `home/agents/kiro/powers/<name>/` folder through Kiro's Powers panel when needed.

None of the five tools need a manual re-sync script anymore (the old `sync-codex-config`/`sync-kiro-config` were removed): every `sudo darwin-rebuild switch` re-applies the merge/symlinks automatically. The merge only recurses into dicts/tables — a list-valued key (e.g. Kiro's `permissions.yaml` `rules` array) is replaced wholesale by the declared value, not merged element-by-element; see `docs/management-policy.md` for the reasoning and what to do if an app is observed appending to such a list at runtime.

### Devin CLI

`nix/agents/devin.nix` declares `permissions.allow`, `deny`, and `ask`. Reads, workspace edits, HTTP/HTTPS fetches, shell execution, and MCP tools are broadly allowed. Common destructive command prefixes are denied; sudo, all Git pushes, and Git invocations using `-C`/`-c` require approval. Prefix rules do not provide OS sandbox isolation. Add durable rules there; these arrays are replaced on the next switch. Undeclared keys, including `devin.org_id`, `shell.setup_complete`, `agent.model`, `theme_mode`, and `version`, remain local. The pre-merge file is backed up under `~/.config/devin/backups/`.

Devin uses the existing `~/.agents/skills` catalog from the `agent-skills` flake input, so no Devin-specific mirror is needed. Verify discovery with `devin skills paths` and `devin skills list --json` after switching.

### Pi and DeepSeek Harness

Pi (`pi`) and DeepSeek Harness (`dsh`) are pinned by the `llm-agents-nix` flake input and installed through `nix/packages.nix`. On macOS, the DeepSeek Harness desktop app is also managed as the `deepseek-harness` Homebrew cask.

On Apple Silicon, `dsh` uses an official Node.js binary pinned in the Nix store: its native loader is incompatible with the machine code emitted by Nix-built Node. The shared Node.js package is unchanged.

- Pi: run `pi`, then `/login` to connect a provider and `/model` to select a model. `~/.pi/agent/AGENTS.md` links to the shared instructions. `nix/agents/pi.nix` merges telemetry preferences and the shared `~/.agents/skills` resource path into `settings.json`, and merges `~/.pi/agent/web-search.json` (web search routing: local RustXNG first, OpenAI subscription search as fallback); model choices, packages, and other undeclared preferences remain local. The declared `skills` array is replaced on switch, so add durable resource paths in that module.
- Web search backend: `rustxng` is installed from its pinned release binary (`nix/pkgs/rustxng.nix`) and runs as a launchd agent on `127.0.0.1:29483` (attribute `com.adachi.rustxng`, job label `org.nix-community.home.com.adachi.rustxng`). Pi installs the search extension once per machine with `pi install npm:pi-web-access`; the extension and the routing config are separate, so a fresh machine needs both. See `docs/web-search-routing.md`.
- DeepSeek Harness: open **DeepSeek Harness** from Applications, or run `dsh web` for the Web UI at `http://127.0.0.1:3080`. Open **Settings → Models** and enter a provider API key. `dsh web --no-open` starts the server without opening a browser.

Credentials, sessions, caches, plugins, and DeepSeek's app-managed settings stay outside Git. See the [Pi model guide](https://pi.dev/docs/latest/models) and [DeepSeek Harness guide](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/user/guide/index.md) for authentication and provider setup.

### Codex profiles

The `~/.codex/{gemini,bedrock,deepseek}.config.toml` files are Codex configuration profiles: plain config files selected at launch with `codex --profile <name>` (for example `codex --profile deepseek`). They are class B symlinks, so editing `home/agents/codex/*.config.toml` takes effect without a switch. The `gemini` and `deepseek` profiles route `google/gemini-3.8-flash` and `deepseek/deepseek-v4.1-flash`, respectively, through Vercel AI Gateway (`env_key = "AI_GATEWAY_API_KEY"`), so launch them with `cdx-gemini` or `cdx-deepseek` on macOS. Install the pinned runtime first with `./install-gateway.sh <BWS-UUID>` from the reviewed varlock-credential-proxy checkout. The private launcher at `~/.local/share/varlock-gateway/current/gateway.sh` supplies a placeholder and authorizes POST /codex/v1/responses. Missing configuration or failed authentication stops the launch. Never set a real key in the shell.

### Linear MCP

All four coding agents receive Linear's official MCP server at `https://mcp.linear.app/mcp`. The configuration contains no API key; the first connection in each client opens Linear's OAuth flow and stores credentials in the client's runtime state.

- Claude Code: start `claude`, then run `/mcp` and authenticate `linear`.
- Codex: run `codex mcp login linear` (the `rmcp` feature is enabled in the managed config).
- Cursor: authenticate `linear` from the MCP panel after the next switch; its config uses the official `mcp-remote` bridge.
- Kiro: connect `linear` from the MCP panel, or run `/mcp auth linear` if prompted.
- Antigravity (CLI / App / IDE / T3 Code): declared in `~/.gemini/config/mcp_config.json` as a Streamable HTTP server (`serverUrl`); run `/mcp` in `agy` (or open Customizations → MCP Servers in the Antigravity App) and authenticate `linear` via OAuth. On switch, existing T3 Code Antigravity provider directories (`~/.t3/userdata/providers/antigravity/*`) are symlinked to share `~/.gemini/config/mcp_config.json` and `~/.gemini/antigravity-cli/mcp_oauth_tokens.json`.

The shared endpoint declaration lives in `nix/agents/mcp.nix`; client-specific transport wiring remains in each tool's config file. Do not copy OAuth tokens or API keys into this repository.

Editor settings managed by Nix on macOS (`nix/editors.nix`, using the same class A merge helper as the AI agent configs above, added in PR10):

- `~/Library/Application Support/Code/User/settings.json` (deep-merged on every switch)
- `~/Library/Application Support/Cursor/User/settings.json` (deep-merged on every switch)
- `~/Library/Application Support/Cursor/User/keybindings.json` (generated file, not merged: its top level is a JSON array, and the merge helper only preserves undeclared keys inside dicts, so keeping it merge-based would silently drop any keybinding added through the GUI on the next switch)
- `~/Library/Application Support/Antigravity/User/settings.json` (deep-merged on every switch)
- `~/Library/Application Support/Antigravity/User/keybindings.json` (generated file, not merged; see Cursor keybindings.json note above)
- `~/Library/Application Support/Antigravity IDE/User/settings.json` (deep-merged on every switch)
- `~/Library/Application Support/Antigravity IDE/User/keybindings.json` (generated file, not merged; see Cursor keybindings.json note above)

Windows-only settings preserved for handoff:

- `home/wezterm/windows.lua`
- `windows/terminal/settings.json`
- `windows/wsl/.wslconfig`

Not managed by Nix:

- Pi authentication (`~/.pi/agent/auth.json`), sessions, caches, extensions, packages, and config backups; DeepSeek Harness credentials, settings, workspaces, plugins, and runtime data
- Devin organization/setup state and config backups (`~/.config/devin/backups/`); only the declared permissions belong in Git
- auth files and credentials, including `~/.codex/auth.json`
- local session and prompt history, including `history.jsonl`, `session_index.jsonl`, `transcription-history.jsonl`, `sessions/`, and `shell_snapshots/`
- telemetry, cache, and state files, including `*.sqlite*`, `cache/`, `.tmp/`, `tmp/`, `models_cache.json`, and `installation_id`
- browser and computer-use runtime state, including `chrome-native-hosts*.json` and `computer-use/`
- tool-managed runtime plugins and system skills, such as Codex `.system` skills

Before pruning Codex runtime state, quit Codex first. Start with cache-only files such as `cache/`, `.tmp/`, `tmp/`, and `models_cache.json`; delete history or SQLite databases only when losing local history/state is intentional.

Update shared skills in `~/agent-skills`, then run `~/.local/bin/skills-push "message"`. For manual edits, run `nix flake update agent-skills --flake ~/.config/nix-darwin` before `darwin-rebuild switch` (not `nix flake lock --update-input ... --flake`, which is invalid syntax).

## macOS Bootstrap

1. Install Nix with flakes enabled.

```bash
curl -fsSL https://install.determinate.systems/nix | sh -s -- install
```

2. Clone this repository.

```bash
mkdir -p "$HOME/.config"
git clone https://github.com/k-adachi-01/dotfiles.git "$HOME/.config/nix-darwin"
```

3. Clone the Agent Skills repository (private; `gh auth login` must be done first if using `gh`):

```bash
gh repo clone k-adachi-01/agent-skills "$HOME/agent-skills"
```

4. Build and switch to the macOS profile for the first time.

```bash
nix run github:nix-darwin/nix-darwin/master#darwin-rebuild -- switch --flake "$HOME/.config/nix-darwin#macbook"
```

After the first switch, start a new login shell once so `/run/current-system/sw/bin` is on `PATH`.

```bash
exec "$SHELL" -l
```

Then use:

```bash
darwin-rebuild switch --flake "$HOME/.config/nix-darwin#macbook"
```

## Nix store missing after reboot

On macOS `/nix` is an APFS volume. After a reboot it can fail to mount, which makes every Nix CLI disappear even though the volume is intact. Do not delete the volume or reinstall Nix. Run:

```bash
/bin/bash ~/.config/nix-darwin/home/bin/nix-store-repair.sh
```

If that does not survive the next reboot, allow the Nix/Determinate/`sh` background items in System Settings → General → Login Items & Extensions. Full steps: [`docs/nix-store-recovery.md`](docs/nix-store-recovery.md).

## Daily Workflow

```bash
cd "$HOME/.config/nix-darwin"

# Edit Nix modules or files under home/
$EDITOR nix/home.nix

# Apply changes
darwin-rebuild switch --flake "$HOME/.config/nix-darwin#macbook"

# Commit and push
git status
git add -A
git commit -m "update environment"
git push
```

## NixOS Home Profile

The Linux PC uses a two-layer model to avoid double management:

- `/etc/nixos` owns machine-specific OS settings: boot, hardware, networking, desktop services, system daemons, firewall, and the local user account.
- This repository owns the user environment through Home Manager: CLI tools, shell, git, tmux, direnv, fzf, editors, and AI-agent config.
- Do not add normal development CLI packages to `/etc/nixos`; add them to `nix/packages.nix` here so macOS and NixOS share one user-level package list.

Validate the user profile:

```bash
cd "$HOME/dotfiles"
nix build '.#homeConfigurations."adachi@nixos".activationPackage' --no-link
```

When applying it manually:

```bash
nix run home-manager/master -- switch --flake "$HOME/dotfiles#adachi@nixos"
```

Linux intentionally disables the private `agent-skills` mirror and macOS-only launchd / Homebrew / `~/Library` editor settings. Shared shell, git, tmux, direnv, fzf, Nixvim, WezTerm Linux config, Zed config, and AI-agent config are still managed.

Apply the NixOS system layer separately:

```bash
sudo nix flake update /etc/nixos
sudo nixos-rebuild switch --flake /etc/nixos#nixos
```

## Continuous Integration

GitHub Actions (`.github/workflows/ci.yml`) runs on every push to `main` and every pull request: `alejandra --check`, `statix check`, `deadnix --fail`, and `gitleaks detect --config .gitleaks.toml`. It does not run `nix build`/`darwin-rebuild build`; run that locally before pushing (see [`AGENTS.md`](AGENTS.md)).

## Authentication

Credentials and secrets are not stored in this repository. After switching on a new Mac, re-authenticate:

```bash
gh auth login
aws configure sso
gcloud auth login
az login
```

Do not commit:

- `.aws/`
- `.azure/`
- `.config/gcloud/`
- `.config/gh/hosts.yml`
- `.ssh/`
- `.gnupg/`
- `.env.keys`
- `DOTENV_PRIVATE_KEY*`

## Migration Notes

The full migration record, risks, and next actions are in:

```text
docs/macos-nix-migration.md
```

## For AI Agents

If you are an AI coding agent editing this repository, read [`AGENTS.md`](AGENTS.md) first. It covers the source map, the required `sudo darwin-rebuild switch` command, and the AI agent configuration classification defined in `docs/management-policy.md`.
