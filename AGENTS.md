# AGENTS.md — dotfiles リポジトリ作業ガイド

このファイルは **このリポジトリ自体を編集する AI agent** 向けです。全プロジェクト共通のコーディングルールは [`home/ai/AGENTS.md`](home/ai/AGENTS.md)（`~/.codex/AGENTS.md` 等として配布される）にあり、役割が異なります。混同しないでください。

## このリポジトリの位置づけ

- パス: `~/.config/nix-darwin`（GitHub: `k-adachi-01/dotfiles`, **Public リポジトリ**）
- `nix-darwin` + `home-manager` による macOS 単一ホスト構成（`darwinConfigurations.macbook`, `aarch64-darwin`, ユーザー `adachi` 固定）
- NixOS では user-level Home Manager profile（`homeConfigurations."adachi@nixos"`）だけを提供する。NixOS の boot/hardware/service/firewall/user account は `/etc/nixos` の責務とし、この public repo へ入れない
- **Public リポジトリであることを常に意識する**: 個人パス・第三者名・APIキー・タイムスタンプ付きランタイム状態を絶対にコミットしない

## 適用コマンド（必ず sudo 付き）

このデバイスは system activation に root 権限を要求する。

```bash
sudo darwin-rebuild switch --flake ~/.config/nix-darwin#macbook
```

`darwin-rebuild switch` で macOS の **App Management** プロンプトが毎回出る場合は、まず **Terminal.app** から実行する（WezTerm / Cursor 統合ターミナルは TCC の身元不一致で許可が永続化しにくい）。GUI アプリ（Zed / WezTerm 等）は Homebrew cask で管理し、`/Applications/Nix Apps` に Nix 由来の `.app` を置かない（`nix/darwin.nix` 参照）。

プレーンな `darwin-rebuild switch` は `system activation must now be run as root` で失敗する。変更を加えたら必ず上記コマンドで適用し、`git status`/`git diff` を確認してからコミットする。

再起動後に `nix` や Nix 由来 CLI が消えたら、store が消えたのではなく **APFS ボリューム `Nix Store` が `/nix` に乗っていない**。Nix 自体は使えないので次を実行する（再インストールや `deleteVolume` はしない）:

```bash
/bin/bash ~/.config/nix-darwin/home/bin/nix-store-repair.sh
```

手順の全体は [`docs/nix-store-recovery.md`](docs/nix-store-recovery.md)。bootstrap が再起動で戻る場合は、システム設定 → 一般 → ログイン項目と拡張機能 → バックグラウンドで許可 で `sh` / Nix / Determinate をオンにする。

ビルドのみ行い適用しない検証（sudo 不要、破壊的変更前に使う）:

```bash
nix build '.#darwinConfigurations.macbook.system' --no-link
```

## ソースマップ

| ソース | 生成先 | 方式 |
|---|---|---|
| `nix/darwin.nix` | macOS system defaults, fonts, system packages | nix-darwin モジュール |
| `nix/apps.nix` | Homebrew casks/brews（GUI アプリはここ。Zed / WezTerm 含む） | nix-homebrew |
| `nix/packages.nix` | macOS/NixOS 共有の user-level CLI 一式（`.app` bundle を持つパッケージは除外） | macOS system packages / NixOS home-manager packages |
| `nix/home.nix` | shell/git/direnv/fzf/tmux | home-manager ネイティブ |
| `nix/nixvim.nix` | Neovim 全設定 | nixvim（Neovim の唯一のソース。`home/config/nvim/` のような別ツリーを作らない） |
| `nix/editors.nix` | VS Code/Cursor/Antigravity/Antigravity IDE の `settings.json`（クラスA merge、`nix/agents/lib.nix` を共用） / `keybindings.json`（home.file symlink、配列トップレベルのため merge 非対応） | 詳細は [`docs/management-policy.md`](docs/management-policy.md) |
| `nix/agents/*` | Claude/Codex/Cursor/Kiro/Devin の user-level 設定、MCP 定義 | 詳細は [`docs/management-policy.md`](docs/management-policy.md) |
| `home/*` | 上記から参照される実ファイル本体 | — |
| `home/zprofile` | `~/.zprofile` | out-of-store symlink（`/nix` 未マウントでも login shell が動く） |
| `home/bin/nix-store-repair.sh` | `~/bin/nix-store-repair` | out-of-store symlink（再起動後の `/nix` 未マウント復旧。OS ツールのみ） |
| `.gitleaks.toml` | 秘密情報スキャン設定（デフォルトルール拡張、Nix SRIハッシュを許可リスト化） | commit 前 `gitleaks protect --staged` と CI `gitleaks detect` の両方が参照 |
| `statix.toml` | statix lint 設定（`repeated_keys` を無効化） | — |
| `.github/workflows/ci.yml` | push/PR ごとの lint + secret scan | 詳細は本ファイルの「検証コマンド」節 |

## AI エージェント設定の管理方式（最重要）

Claude Code / Codex / Cursor / Kiro / Devin の設定は、[`docs/management-policy.md`](docs/management-policy.md) が定義する **クラスA（宣言データ・merge）/ クラスB（静的アセット・symlink）/ クラスC（ランタイム状態・管理外）** の3分類に従う。**ツールごとに管理方式を独自に決めない。** 新しい設定項目を追加するときは、まず「アプリがそのファイルに書き込むか」を確認し、書き込むならクラスA、書き込まないならクラスBとして扱う。

同ドキュメントの「移行状況」表で各ツールが現在どちらの方式で実装されているかを確認すること。移行完了前のツールは、旧方式（seed-only または Nix store symlink）の制約がまだ有効。

やってはいけないこと:

- `~/.codex/*`, `~/.claude/*`, `~/.cursor/*`, `~/.kiro/*`, `~/.config/devin/*`, `~/.gemini/antigravity-cli/settings.json`, `~/.gemini/config/mcp_config.json` を直接編集して「設定した」つもりにならない。これらは生成先であり、変更は必ず `nix/agents/*` または `home/agents/*` に対して行い、`sudo darwin-rebuild switch` で反映する
  - 例外: クラスB ファイル（`~/.codex/AGENTS.md`、`~/.claude/statusline.py`、`~/.cursor/statusline.sh` 等）は repo への symlink なので、`home/agents/*` を編集すれば switch なしで即反映される
- クラスA移行済みのツールで、宣言外キー（アプリが書いた実行時状態）を repo 側の attrset へ無条件にコピーしない。昇格は `agents-diff` で確認してから明示的に行う
- Codex/Claude Code/Cursor/Kiro/Devin/agy の6ツールすべてが統一モデルへ移行済み（既存4ツールはPR6〜PR8完了、Devin・agyも同じmerge基盤を使用）。`nix/agents/*.nix` や `home/agents/*/*` を編集したら `sudo darwin-rebuild switch` だけで自動的に merge/link される。Kiro Powerのパッケージは `plugin.json` を含む Agent Plugins形式で管理し、インストール登録はKiro UIに任せる。`sync-codex-config`/`sync-kiro-config` のような手動再同期スクリプトはもう存在しない
- Devin: `nix/agents/devin.nix` で `~/.config/devin/config.json` の `permissions.allow`・`deny`・`ask` を宣言し、switch 時に deep-merge する。読み取り・workspace内編集・Web取得・shell・MCPを広く許可し、Git変更破棄をdeny、`rm -rf`/`rm -fr`・sudo・git push・Gitの `-C`/`-c` 形式をaskとする。各リストは全置換されるため、恒久化するルールはNix側へ追加する。組織ID・初期設定状態・モデル・テーマ・version はローカルに保持する。共有 skills は既存の `~/.agents/skills` を読み込み、専用同期処理は設けない
- ターン終了ガード（Stop hook）: `home/bin/agent-task-finish-guard.sh` を `~/bin` に link し、ターン中に新しいcommitができた場合だけ、必要なドキュメント・Linear更新を1回確認する。`UserPromptSubmit` で開始時のHEADを記録し、Stop時に比較する。Devinは `config.json`、Kiroは `hooks/task-finish-guard.json`、Codexは開始側を `config.toml`・Stop側を `hooks.json` に宣言する（reason-network/herdr所有の既存hookを温存するため、Codexの2つのhookソースを併用する）。piも `extensions/task-finish.ts` から同じスクリプトを呼ぶ。仕様・使い方・運用手順の変更で古くなった説明、直接対応するissueの完了・ブロック・重要な方針変更だけを反映し、作業ログや重複する進捗コメントは追加しない。状態はTMPDIRのクラスCで、通知前に消費してループを防ぐ。開始時の記録がない場合やGit管理外では何も促さない。Codexで新しいhook定義を使うには `/hooks` でのtrustが必要。
- agy: `nix/agents/agy.nix` で `~/.gemini/antigravity-cli/settings.json` の `permissions.allow`・`deny`・`ask` と `~/.gemini/config/mcp_config.json` の `mcpServers.linear`（Antigravity CLI/App/IDE 共通のグローバル MCP 設定）を宣言し、switch 時に deep-merge する。さらに T3 Code が起動する Antigravity ACP（`~/.t3/userdata/providers/antigravity/*`）にも `config/mcp_config.json`・`config/skills` と `antigravity-acp/mcp_oauth_tokens.json` を symlink で継承する（インスタンス ID はハードコードせず既存ディレクトリを動的に走査）。ルールは `action(target)` 形式（`command`/`read_file`/`write_file`/`read_url`/`execute_url`/`mcp`）で、評価順は deny > ask > allow。`command` は単語単位の先頭一致、`regex:` 指定時は空白区切りトークンごとのアンカー付き正規表現。`command(*)`・`read_url(*)`・`mcp(*)` を許可し、Git変更破棄・強制pushをdeny、`rm -rf`/`rm -fr`・sudo・Gitの `-C`/`-c` 形式をaskとする（agyのルールには Kiro のような除外指定がなく Go 正規表現に lookahead もないため、sudo は deny 例外を表現できず ask にする）。各リストは全置換されるため、`/permissions` で追加したルールを恒久化する場合はNix側へ追加する。`trustedWorkspaces`・`allowNonWorkspaceAccess`・`colorScheme` や他のローカル MCP サーバー定義はローカルに保持する
- merge は辞書のみ再帰処理する。配列（例: Kiro `permissions.yaml` の `rules`）は宣言側で丸ごと置き換わり、要素単位のマージはしない。配列に対するアプリの追記を保持したくなったら、そのフィールドをクラスCへ動かすことを検討する
- クラスBファイルを追加・編集するときは、必ず各 `nix/agents/<tool>.nix` 内の `mkLink` ヘルパー（`config.lib.file.mkOutOfStoreSymlink` のラッパー）経由にする。`.source = ../../home/...` のような生の Nix パス参照を書くと、eval・build は問題なく通るのに実体は Nix store コピーへ静かに退化し、「repo を編集すれば switch 不要で即反映」という前提が崩れる。過去に `.claude/AGENTS.md`・`.claude/CLAUDE.md`・`.cursor/AGENTS.md`・`.agents/AGENTS.md` の4箇所で実際にこれが起きていた（PR11で修正、詳細は `docs/management-policy.md`）。新規/既存のクラスBエントリを触ったら `.source` の右辺が `mkLink "..."` になっているか目視確認すること

## Agent Skills

- 共有 skills は別リポジトリ `/Users/adachi/agent-skills`（private, `k-adachi-01/agent-skills`）を flake input `path:/Users/adachi/agent-skills` として取り込む
- 配布先は `nix/agents/default.nix` の `programs.agent-skills.targets` で管理する（`~/.agents/skills`, `~/.claude/skills`, `~/.cursor/skills`, `~/.gemini/config/skills` は symlink-tree、Codex/Kiro は rsync ミラー、Devin は `~/.agents/skills` を直接読む）。Antigravity（App / CLI / IDE / ACP）共通の個人 skills は `~/.gemini/config/skills` であり、モジュール組み込みの `antigravity` ターゲット（既定はレガシー IDE 向け `~/.gemini/antigravity/skills`）の `dest` を上書きして配布する。T3 Code の Antigravity ACP（`~/.t3/userdata/providers/antigravity/*`）は `nix/agents/agy.nix` で `config/skills` を symlink 継承する
- `darwin-rebuild` の Nix 評価中に GitHub 認証は不要。新 Mac では `~/agent-skills` を clone する bootstrap が必要（詳細は `docs/management-policy.md`）
- `~/agent-skills` 編集後は switch の前に `nix flake update agent-skills --flake ~/.config/nix-darwin`（または `cd ~/.config/nix-darwin && nix flake update agent-skills`）を実行しないと `NAR hash mismatch` になる。`skills-push` が自動で行う

## 秘密情報・ローカル情報の防御

コミット前に必ず確認する:

- `.aws/`, `.azure/`, `.config/gcloud/`, `.config/gh/hosts.yml`, `.ssh/`, `.gnupg/`, `.env*`, `*.pem`, `*.key`, `auth.json`, `DOTENV_PRIVATE_KEY*` を含めない
- `home/agents/codex/config.toml` などクラスAの seed/宣言ファイルに `[projects.*]` のようなランタイム状態（プロジェクトパス、第三者名を含みうる）やタイムスタンプ付きキャッシュパスを混入させない（詳細は `home/ai/AGENTS.md` の Codex/Kiro 設定運用節）
- 迷ったら `docs/management-policy.md` の分類表とクラスC一覧を確認する

## 検証コマンド

```bash
git status --short --branch
nix build '.#darwinConfigurations.macbook.system' --no-link   # sudo 不要のビルド検証
nix build '.#homeConfigurations."adachi@nixos".activationPackage' --no-link  # NixOS user profile 検証
alejandra --check . && statix check . && deadnix --fail .      # CI（.github/workflows/ci.yml）と同じ lint
gitleaks protect --staged --config .gitleaks.toml              # commit 前の秘密情報チェック
sudo darwin-rebuild build --flake ~/.config/nix-darwin#macbook  # 適用前のフル検証
sudo darwin-rebuild switch --flake ~/.config/nix-darwin#macbook
agents-diff                                                     # 次の switch での変更点とアプリ所有キーの確認（読み取り専用）
```

CI（GitHub Actions, `.github/workflows/ci.yml`）は push/PR ごとに lint（alejandra/statix/deadnix）と gitleaks を実行する。フルの `nix build`/`darwin-rebuild build` は CI に含めていない。これは必ずローカルで実行すること。

NixOS で通常の開発 CLI を増やす場合は `/etc/nixos` ではなく `nix/packages.nix` に追加する。`/etc/nixos` に置くのは boot/hardware/networking/desktop services/system daemons/firewall と、ログインに必要な最小限の user account 設定だけに限定する。

## 変更後の運用

dotfiles を更新した後は、ユーザーへ確認せず `k-adachi-01/dotfiles` へ commit・push する（詳細は `home/ai/AGENTS.md` の dotfiles 管理節）。git 履歴は書き換えない（force-push・rebase -i・reset --hard は使わない）。
