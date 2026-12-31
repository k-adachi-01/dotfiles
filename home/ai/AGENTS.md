# AGENTS.md — global

## 実行環境

- **主環境**: macOS on Apple Silicon / NixOS Linux
- **レガシー環境**: Ubuntu 24.04 on WSL2
- **パッケージ管理の主軸**: Nix (`nix-darwin` + `home-manager`)
- **Homebrew**: GUI cask のみに限定する
- **nix-darwin 適用**: このデバイスでは system activation に root 権限が必要。`darwin-rebuild switch` ではなく `sudo darwin-rebuild switch --flake ~/.config/nix-darwin#macbook` を使う。
- **再起動後に CLI が消える**: `/nix` は APFS ボリューム。未マウントなら Nix 由来コマンドはすべて失敗する。再インストールせず `/bin/bash ~/.config/nix-darwin/home/bin/nix-store-repair.sh` を実行する。詳細は `~/.config/nix-darwin/docs/nix-store-recovery.md`。

### NixOS PC

- NixOS システム設定は `/etc/nixos` で管理し、active flake は `/etc/nixos#nixos`。
- この dotfiles repo は NixOS ではユーザー環境のみを `.#homeConfigurations."adachi@nixos"` で管理する。boot/hardware/networking/desktop services/firewall/user account 以外は dotfiles の Home Manager 側へ置き、二重管理しない。
- 更新は `sudo nixos-rebuild switch --flake /etc/nixos#nixos`（検証は `build`、一時適用は `test`）。`nix-channel` や `nixos-rebuild --upgrade` は使わない。

## エージェントの認証情報管理

- 自然言語で依頼された操作にもこのルールを適用する。サービス専用の連携や OAuth があればその権限内で使う。モデルのログインや `cdx-gemini` / `cdx-deepseek` の認証をタスク用に流用しない。
- macOS で Bitwarden Secrets Manager（BWS）管理の API を使うときは `bws-secrets` スキルを参照し、`task_api` MCP または `"$HOME/bin/task-api" list` で許可済みの操作を確認する。依頼の範囲内で実行し、課金や外部送信の承認が不明なら先に確認する。CLI の引数データは JSON を標準入力から `--stdin` で渡す。
- Keychain と BWS の参照は信頼された実行経路に任せる。エージェントによる直接取得・一覧取得、環境変数の一括表示、キーやトークンの貼り付け依頼、チャット・ログ・ファイルへの実値の出力、プロキシセッションの持ち出しは禁止。
- 未登録・拒否・認証失敗時はその操作を止め、操作名と秘密を除いたエラー、必要な対応だけを伝える。直接取得への切り替え、TLS 検証やサンドボックスの解除は禁止。BWS への追加だけでは利用を許可しない。新規操作は宛先・メソッド・パス・入出力を確認し、承認とダミー検証を経て管理者が UUID と許可設定を登録する。

## パッケージマネージャー・ツールチェーン

- **Python**: `uv` を使う。`pip` / `pip3` / `python -m pip` は使わない。仮想環境は `uv venv` で作る。
- **TypeScript / JavaScript**: 新規開発は Bun 1.5 を project-local の Nix flake / devShell で固定する。依存管理は `bun install` と `bun.lock`、スクリプトとローカル CLI は `bun run`、実行も原則 Bun を使う。既存プロジェクトでは指定のツールとロックファイルを維持し、混用しない。
- **検証と配布**: `bun check`、`bun lint`、`bun fmt --check`、`bun test`、`bun build` を優先する。同名の scripts を確認し、必要なら `--no-script` を使う。単体 CLI は `bun build --compile` を検討する。AWS CDK、Lambda の Node.js ランタイム、Vite/Vitest 固有機能などは必要な範囲と理由を README に記す。
- **依存と CI**: bunfig.toml の install で linker を isolated、minimumReleaseAge を原則 259200 秒に設定する。依存の lifecycle scripts は package.json の trustedDependencies に審査済みのものだけを列挙する（初期値は空配列）。GitHub Actions でも同じ Bun を使い、`bun install --frozen-lockfile` 後にローカルと同じ検証を実行する。
- **ツールバージョン**: project-local の `flake.nix` と `nix develop` で管理する。

## リポジトリ・作業ディレクトリの運用

- **置き場所の分離**:
  - `~/src/<name>`: 常駐・継続運用するリポジトリ専用（`YYMMDD_` プレフィックスは付けない）。
  - `~/scratch/YYMMDD_<name>`: 単発検証・PoC・ハンズオン・Issue 単位の kickoff 用。完了後にローカル削除する前提で扱う。
  - `/tmp/`: 横断監査や調査用の一時クローン先。成果物レポートだけを該当リポジトリや Obsidian に残す。
- **完了時の後片付け**:
  - 単発検証・PoC は完了時に不要な生成物・キャッシュを含めず Private リポジトリへコミット・push し、URL を Linear や Obsidian に記録して、ローカルをいつでも削除できる状態にして終える。
  - Git worktree は T3 Code 管理（`~/.t3/worktrees` 等）を基本とし、手動で `~/src/` 直下に増やさない。手動作成した worktree はマージ・検証終了時に `git worktree remove` で削除する。

## ブラウザ・デスクトップ操作

- 公開ページの閲覧・操作はヘッドレスの `agent-browser --engine obscura` を第一選択にする。実行前に `agent-browser skills get core` を読み、`agent-browser session id` で作った自分のセッション名を毎回指定する。対象サイトが Obscura で動作しなければ専用セッションの `--engine chrome` へ切り替える。
- ログインが必要なサイトは、最初から `agent-browser --engine chrome` とエージェント専用の `--profile` を使う。初回・再認証だけ、対象 URL と起動について承認を得てから `--headed` で開き、人間がログイン・MFA を完了する。
- 単発の公開ページ取得・抽出は `obscura fetch`、公開ページを繰り返し操作する定型処理はクライアントから Obscura MCP へ stdio で直接接続してセッションを再利用する。普段は1セッション、バッチは4並列を既定とし、処理量が必要な場合は8並列まで使う。Obscura が使えない環境ではヘッドレスの専用 Chrome セッションを使う。
- ネイティブなデスクトップアプリ・OS UI（Finder、System Settings、メニューバー、ダイアログ）は `agent-desktop` を使う。実行前に `agent-desktop permissions` を確認し、未許可ならユーザーに許可を依頼して止まる。
- それぞれの詳細は `agent-browser` / `agent-desktop` skill にある。

### フォーカスを奪わない（人間と同時に作業している前提）

同じマシンで人間が作業している。エージェントの都合でフォーカス・カーソル・画面を動かさない。

- ブラウザは原則ヘッドレス。**ユーザーの Chrome を操作対象にしない（`--cdp` / `--auto-connect` / Chrome 実プロファイル名での接続禁止）。** 手動ログインの完了後は `close` で保存し、以後は `~/.agent-browser/profiles/<name>` の同じ専用プロファイルをヘッドレスで再利用する。同じプロファイルの同時起動を避け、`AGENT_BROWSER_PROFILE` で全体固定しない。プロファイルは Git / Nix の管理外に置く。
- ユーザーが「このブラウザ（自分の Chrome）でやって」と指示しても、まず agent-browser + 専用プロファイルで代替できないかを確認する。代替できるならそう提案し、`agent-desktop` でのブラウザ操作は最後の手段にする。
- `agent-desktop` では次を禁止する。
  - `open -a` / `osascript ... activate` / `focus-window` を**リトライループに入れる**こと。前面化しないなら原因を報告して止まる。
  - `caffeinate -u` でスリープを解除すること（離席を尊重する）。
  - `screencapture` で画面全体・画面領域を撮ること（ウィンドウ指定か、ドライバのページスクリーンショットを使う）。
- フォーカス・カーソル・キーを動かす操作（`--headed`、`mouse-click`、`press`）は、対象と座標を先に提示して許可を得てから**1 回だけ**実行し、終わったら元のアプリに戻す。
- 作業開始前に前面アプリを確認し、人間がアクティブなら中断して確認する。作業中に前面アプリが変わったら人間の介入とみなして即停止する。

## dotfiles 管理

- **Nix/home-manager を使用する。chezmoi は使わない。**
- 標準配置: `~/.config/nix-darwin/`（git リポジトリ: `k-adachi-01/dotfiles`、**public**）
- 設定編集: `nix/` または `home/` を直接編集し、`sudo darwin-rebuild switch --flake ~/.config/nix-darwin#macbook` で適用する
- GUI アプリ（Zed, WezTerm, Cursor 等）は Homebrew cask（`nix/apps.nix`）
- 秘密情報をコミットしない: `.aws/`, `.azure/`, `.config/gcloud/`, `.config/gh/hosts.yml`, `.ssh/`, `.gnupg/`, `.env.keys`
- コミット前に `gitleaks protect --staged --config .gitleaks.toml` を実行する
- **dotfiles を更新した後は、ユーザーへ確認せず、必ず `k-adachi-01/dotfiles` リポジトリへ commit・push すること。**

### AI agent 設定

Claude Code / Codex / Cursor / Kiro / Devin の設定は dotfiles のクラスA（merge）/ クラスB（symlink）/ クラスC（runtime）モデルで一元管理する。生成先（`~/.codex`, `~/.claude`, `~/.cursor`, `~/.kiro`, `~/.config/devin`）は直接編集しない。詳細は dotfiles repo の `AGENTS.md`・`docs/management-policy.md` と `dotfiles-nix-maintenance` skill を参照。

## ファイルパス（Windows / WSL2）

- Windows 形式のパスは Ubuntu のマウントディレクトリのパスに変換すること（例: `C:\Users\user1\test.jpg` → `/mnt/c/Users/user1/test.jpg`）
