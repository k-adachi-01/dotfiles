#!/bin/bash
# macOS 26 / Apple Silicon。引数なしは診断のみ。sudo で起動しない。
set -eu
if [[ $OSTYPE != darwin* || $EUID == 0 ]]; then
  echo 'macOS の一般ユーザーで実行してください。' >&2
  exit 1
fi

case ${1:---status} in
  --run)
    shift
    if (( $# == 0 )); then echo '--run COMMAND [ARG ...]' >&2; exit 2; fi
    # 画面は消灯可。子コマンドが終わるとアイドルスリープ抑止を解除。
    exec /usr/bin/caffeinate -i "$@"
    ;;
esac
if (( $# > 1 )); then echo 'オプションは1つずつ指定してください。' >&2; exit 2; fi

case ${1:---status} in
  --status)
    /bin/df -h "$HOME"
    /usr/sbin/sysctl vm.swapusage
    /usr/bin/memory_pressure -Q
    echo 'メモリ上位 (RSS は KiB) とゾンビ (STAT が Z で始まる行)'
    /bin/ps -m -U "$(/usr/bin/id -un)" -o pid,ppid,state,rss,comm |
      /usr/bin/awk 'NR <= 11 || $3 ~ /^Z/'
    echo 'ログイン・バックグラウンド項目を確認: /usr/bin/sfltool dumpbtm | less'
    echo 'スリープを抑止中のプロセスを確認: pmset -g assertions'
    ;;
  --claude)
    # このホストでは JSON を直接書き換えず、宣言済みキーを Home Manager でマージ。
    echo 'Claude Code の履歴保持を7日に短縮すると古い会話を再開できなくなる場合があります。'
    echo 'sudo darwin-rebuild switch --flake ~/.config/nix-darwin#macbook'
    echo '未適用の変更を含むシステム全体を適用します。続けるには APPLY と入力してください。'
    [[ -t 0 ]] && read -r answer && [[ $answer == APPLY ]] || exit 1
    sudo darwin-rebuild switch --flake "$HOME/.config/nix-darwin#macbook"
    [[ $(/usr/bin/plutil -extract cleanupPeriodDays raw "$HOME/.claude/settings.json") == 7 ]]
    echo 'cleanupPeriodDays = 7 を確認しました。'
    ;;
  --preview|--clean)
    # macOS 同梱の Perl でファイル名を分割せず処理。共有 /tmp やセッションは対象外。
    exec /usr/bin/perl - "$1" <<'PERL'
use strict;
use warnings;
use Cwd qw(abs_path);
use File::Find;
use Fcntl qw(:mode);
my $home = abs_path($ENV{HOME}) or die "HOME unavailable\n";
die "Invalid HOME\n" if $home eq '/';
my $derived = "$home/Library/Developer/Xcode/DerivedData";
my $temp = "$home/Library/Caches/ai-agent-tmp";
my $cutoff = time - 10800;

# 開いているファイルをデバイス番号と inode で照合。取得失敗なら中止。
sub open_files {
    my (%busy, $device);
    open my $fh, '-|', '/usr/sbin/lsof', '-nP', '-FDi', '-u', $< or die $!;
    while (<$fh>) {
        undef $device if /^f/;
        $device = hex($1) if /^D(0x[0-9a-f]+)/i;
        $busy{"$device:$1"} = 1 if /^i(\d+)/ && defined $device;
    }
    close $fh or die "lsof failed\n";
    return \%busy;
}
my $busy = open_files();
sub eligible {
    my ($path) = @_;
    my @s = lstat $path;
    return unless @s && S_ISREG($s[2]) && $s[3] == 1 && $s[4] == $<;
    return if $s[9] > $cutoff || $busy->{"$s[0]:$s[1]"};
    return join ':', @s[0,1,7,9,10];
}

my %files;
for my $root ($derived, $temp) {
    next unless -d $root && (abs_path($root) // '') eq $root;
    find({no_chdir => 1, wanted => sub {
        my $path = $File::Find::name;
        # Xcode のチェックアウト、製品、ログ、インデックスには触れない。
        if ($root eq $derived) {
            return if $path eq $root;
            unless ($path =~ m{^\Q$root\E/[^/]+(?:/Build(?:/Intermediates\.noindex(?:/.*)?)?)?\z}s) {
                $File::Find::prune = 1;
                return;
            }
            return unless $path =~ m{^\Q$root\E/[^/]+/Build/Intermediates\.noindex/};
        }
        my $id = eligible($path);
        $files{$path} = $id if defined $id;
    }}, $root);
}
for (sort keys %files) {
    (my $display = $_) =~ s/([[:cntrl:]\\])/sprintf("\\x%02x", ord $1)/ge;
    print "$display\n";
}
printf "削除候補 %d 件\n", scalar keys %files;
exit unless %files && $ARGV[0] eq '--clean';
open my $tty, '<', '/dev/tty' or die "Terminal required\n";
print STDERR "Xcode・ビルド・一時ファイルの利用を停止済みで、完全削除する場合のみ DELETE と入力: ";
exit 1 unless ($tty->getline // '') eq "DELETE\n";
$busy = open_files();
my $removed = 0;
for my $path (sort keys %files) {
    # 確認中に変更、移動、リンク化、使用開始されたものは飛ばす。
    next unless (abs_path($path) // '') eq $path;
    next unless (eligible($path) // '') eq $files{$path};
    unlink $path or die "unlink failed: $!\n";
    ++$removed;
}
printf "削除 %d 件、スキップ %d 件\n", $removed, scalar(keys %files) - $removed;
PERL
    ;;
  *) echo "Usage: $0 [--status | --preview | --clean | --claude | --run COMMAND ...]" >&2; exit 2 ;;
esac
