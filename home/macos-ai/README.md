# AI コーディング中の Mac を軽くする

Apple Silicon 搭載 MacBook、macOS Tahoe 26 の日本語表示を想定。Claude Code、Cursor、Codex、Gemini CLI などを並行して使うときは、まず普段の負荷で診断し、変更後も同じ作業で比べます。

## まず診断する

```bash
cd ~/.config/nix-darwin/home/macos-ai
./optimize-macos-for-ai-agents.sh
```

引数なし（`--status`）では設定もファイルも変更しません。スクリプト自体は一般ユーザーで実行します。**sudo が必要なのは、下記の Nix 設定を適用する処理だけです。**

- [ ] `df -h "$HOME"` の Avail を確認。ビルドやスワップで空きが急減するなら、まず再生成できる大きな成果物を探します。容量の目安は `du -sh ~/Library/Developer/Xcode/DerivedData ~/Library/Caches/ai-agent-tmp` で確認できます。
- [ ] `sysctl vm.swapusage` の used と `memory_pressure -Q` を確認。「アクティビティモニタ」→「メモリ」下部のメモリプレッシャーが黄・赤で続く場合は、並列ビルドや不要なタブを減らします。スワップファイルは手で削除しません。
- [ ] 一覧の RSS は常駐メモリ量（KiB）。STAT が Z で始まる行は終了済みのゾンビです。繰り返し残る場合は `ps -p 1234 -o pid,ppid,state,comm` の 1234 をその行の PPID に置き換え、親を特定します。作業を保存し、該当アプリやタスクランナーを通常終了して再起動します。ゾンビ自体やシステムプロセスに kill を送りません。

## 必要なときだけ実行する

### 長時間のタスク

```bash
./optimize-macos-for-ai-agents.sh --run claude
# テストを実行するプロジェクト内での同等の例
caffeinate -i pnpm run test
```

指定コマンドはすぐに起動します。終了までアイドルスリープを抑え、画面の消灯は許可します。既存のプロセスなら `caffeinate -i -w 1234` に対象の PID を指定します。`pmset -g assertions` で確認できます。蓋を閉じた場合や電池切れには対応できません。

### 3時間以上更新されていないファイルを掃除する

```bash
./optimize-macos-for-ai-agents.sh --preview
# 内容を確認し、Xcode、ビルド、関連タスクを止めてから実行
./optimize-macos-for-ai-agents.sh --clean
```

**一覧の全件を完全削除する場合だけ、端末で DELETE と入力します。** それ以外は中止します。ゴミ箱には入りません。次回のビルドは遅くなることがあります。

| 対象 | 範囲 |
| --- | --- |
| `~/Library/Developer/Xcode/DerivedData/*/Build/Intermediates.noindex/` | 再生成できる中間ファイル。製品や SourcePackages は保持 |
| `~/Library/Caches/ai-agent-tmp/` | 自分で破棄可能と決めた一時ファイル専用。未作成ならスキップ |

自分が所有する通常ファイルだけを対象にし、リンク、複数のハードリンクを持つファイル、同じユーザーの `lsof` で使用中と分かるファイルを除外します。確認後に再検査しますが、別プロセスとの競合は完全には防げません。共有の `/tmp`、通常の `$TMPDIR`、会話履歴は走査しません。

一時領域を使う例です。使い捨ての出力だけを生成するコマンドに限定してください。

```bash
mkdir -p -m 700 "$HOME/Library/Caches/ai-agent-tmp"
TMPDIR="$HOME/Library/Caches/ai-agent-tmp" mktemp
```

### Claude Code の会話保持を7日にする

- [ ] 必要な会話を先に保存します。古いセッションが削除されると再開できません。
- [ ] このリポジトリでは [Claude の宣言](../../nix/agents/claude.nix) に `cleanupPeriodDays = 7;` を設定済みです。通常の switch でも有効になるため、事前に `git status --short` でほかの変更も確認してください。

```bash
./optimize-macos-for-ai-agents.sh --claude
```

`APPLY` と入力すると **システム全体** に `sudo darwin-rebuild switch --flake ~/.config/nix-darwin#macbook` を実行し、反映値を検査します。Home Manager が `~/.claude/settings.json` に数値の `"cleanupPeriodDays": 7` をマージし、宣言外のキーは保持します。JSON 全体を置き換えないでください。保持日数を戻すには Nix の値を元の日数に変えて再度 switch します。削除済みの履歴は戻りません。[Claude Code 設定](https://code.claude.com/docs/en/settings)

## 手動設定チェックリスト

Mac の各項目は  →「システム設定」から始めます。変更前の状態を控え、必要な機能は残してください。

- [ ] **[Spotlight](https://support.apple.com/ja-jp/guide/mac-help/mchl54d95e8a/26/mac/26)** →「検索のプライバシー」→「＋」。選択画面で ⇧⌘G を押し、下の候補から実在するフォルダを1つずつ指定して「選択」→「完了」。除外すると Finder の検索でも見つけにくくなるため、まず生成物だけで試します。戻すにはリストから選んで「−」。
  - `~/Library/Developer/Xcode/DerivedData`、`~/Library/Caches/ai-agent-tmp`
  - `~/Projects`、`~/Code`。ソースを検索するなら、各プロジェクトの `node_modules`、`target`、`.next` などに絞ります。
  - `~/.claude`、`~/.cursor`、`~/.codex`、`~/.gemini`。ドットフォルダは Spotlight が既に無視している場合が多く、追加の効果は環境によります。
- [ ] **Apple Intelligence と Siri** →「Apple Intelligence」をオフにして確認。作文ツールや要約も使えなくなります。
- [ ] **アクセシビリティ** →「ディスプレイ」→「透明度を下げる」をオン。
- [ ] **アクセシビリティ** →「[視差効果](https://support.apple.com/ja-jp/guide/mac-help/mchlc03f57a1/26/mac/26)」→「視差効果を減らす」をオン。旧版では「ディスプレイ」内にあります。
- [ ] **[iCloud](https://support.apple.com/ja-jp/126628)**。同期を維持するならコードをホーム直下の `~/Code` などに移し、未追跡ファイルや隠しファイルも含めて確認します。同期全体を止めるなら「自分の名前」→「iCloud」→「ドライブ」（または「iCloud Drive」）→「“デスクトップ”フォルダと“書類”フォルダ」をオフ →「完了」。既存ファイルは iCloud Drive に残り、Mac に新しい空のフォルダができます。二重コピーによる容量増加に注意してください。
- [ ] **一般** →「[Time Machine](https://support.apple.com/ja-jp/guide/mac-help/mh15622/26/mac/26)」→「オプション」→「＋」→ 再生成できる DerivedData や専用一時フォルダを選択 →「除外」→「完了」。未コミットのコードや設定はバックアップに残します。除外してもローカルスナップショットには含まれます。`tmutil isexcluded ~/Library/Developer/Xcode/DerivedData` と `tmutil listlocalsnapshots /` で確認できます。
- [ ] **一般** →「[ログイン項目と機能拡張](https://support.apple.com/ja-jp/guide/mac-help/-mtusr003/mac)」→「ログイン時に開く」で不要なアプリを選択 →「−」。バックグラウンド項目も確認し、Nix、Determinate、必要なセキュリティ機能は維持します。`sfltool dumpbtm | less` の出力には個人パスが含まれるため、共有に注意します。
- [ ] **[Chrome](https://support.google.com/chrome/answer/12929150?hl=ja)** 右上「︙」→「設定」→「パフォーマンス」→「メモリセーバー」をオン。常時接続が必要な開発サイトは「常にアクティブにするサイト」に追加します。
- [ ] **[バッテリー](https://support.apple.com/ja-jp/guide/mac-help/mchlfc3b7879/26/mac/26)** →「オプション」→「電源アダプタ使用時はディスプレイがオフのときに自動でスリープさせない」をオン →「完了」。消費電力が増えるため、特定のタスクだけなら上記の `--run` で十分です。
