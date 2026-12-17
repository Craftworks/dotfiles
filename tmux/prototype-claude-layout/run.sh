#!/usr/bin/env bash
# PROTOTYPE, throwaway (issue #69): when working with Claude Code, should the
# editor live in another tmux window or in a pane beside Claude?
#
#   bash run.sh            on a practice repository, both layouts side by side
#   bash run.sh DIRECTORY  on a real repository (Claude can edit it for real)
#   bash run.sh clean      end it and delete ~/.cache/tmux-prototype-69
#
# Two sessions are started on the same directory so the layouts can be compared
# on the same task:
#   window-layout   window 1 claude, window 2 nvim   (full-screen each)
#   pane-layout     one window: claude left, nvim right
# C-b s lists the sessions, C-b ( and C-b ) switch between them.
#
# Double-click a file path in the Claude output: it opens in that session's
# Neovim (at :LINE when the path has one), as sketched in #64. The same click
# works in both layouts; only where Neovim lives differs. Claude Code's own
# click-to-view (a plain click in its fullscreen renderer) still works as well:
# try that first, it may make opening in Neovim unnecessary.
#
# Nothing is installed. tmux runs on a server of its own with a temporary
# config, so ~/.tmux.conf and other sessions are not touched. Neovim uses your
# normal config (so the file explorer from #62 is there if it is installed).
# The script is self-contained: copy it to a server and run it there.
set -euo pipefail

base="$HOME/.cache/tmux-prototype-69"
sock=proto69

die() { echo "prototype: $*" >&2; exit 1; }
t() { tmux -u -L "$sock" -f "$base/tmux.conf" "$@"; }

command -v tmux >/dev/null || die "tmux is not installed (macOS: brew install tmux)"
command -v nvim >/dev/null || die "nvim is not installed"
command -v git >/dev/null || die "git is not installed"

if [[ ${1:-} == clean ]]; then
  tmux -L "$sock" kill-server 2>/dev/null || true
  rm -rf "$base"
  echo "prototype: cleaned up"
  exit
fi
[[ ${1:-} != -* ]] || die "usage: bash run.sh [DIRECTORY | clean]"
[[ -z ${TMUX:-} ]] || die "run this outside tmux"

make_practice() {
  local repo=$base/practice
  [[ -d $repo/.git ]] && return
  mkdir -p "$repo/src"
  (
    cd "$repo"
    git init -q
    git config user.name >/dev/null || git config user.name prototype
    git config user.email >/dev/null || git config user.email prototype@example.invalid
    git config commit.gpgsign false
    cat > src/app.py <<'PY'
def parse(line):
    key, _, value = line.partition("=")
    return key.strip(), value.strip()


def load(path):
    with open(path) as f:
        return dict(parse(l) for l in f if "=" in l)


def main():
    print(load("app.conf"))


if __name__ == "__main__":
    main()
PY
    cat > src/util.py <<'PY'
import time


def retry(fn, times=3):
    for i in range(times):
        try:
            return fn()
        except Exception:
            time.sleep(i)
    raise RuntimeError("gave up")
PY
    printf 'timeout=30\nretries=3\n' > app.conf
    printf '# practice\n\nsrc/app.py reads app.conf. src/util.py has a retry helper.\n' > README.md
    git add -A && git commit -qm "feat: first version"
  )
}

write_guide() {
  cat > "$base/guide.txt" <<'EOF'
== Claude と一緒に作業するとき、エディタは別ウィンドウか、横のペインか ==

  window-layout   ウィンドウ 1 = claude / ウィンドウ 2 = nvim   (C-b 1, C-b 2)
  pane-layout     1 つのウィンドウに claude (左) と nvim (右)  (C-b 矢印か クリックで移動)

  セッション切り替え: C-b s (一覧)、C-b ( と C-b )
  最大化: C-b z (もう一度で戻る)     切り離し: C-b d     後片付け: bash run.sh clean

-- 同じ作業を両方でやってみる --
  1. claude に「src/app.py の parse を、コメント行 (# で始まる行) を無視するように直して。
     関連する src/util.py も見て」と頼む
  2. 返事の中のファイルパス (src/app.py:3 など) をダブルクリック → nvim で開く
     (claude 自身の画面分割表示は、1 回クリック。fullscreen・幅 110 以上のとき)
  3. nvim 側で差分を読み、直接少し直し、claude に戻って続きを頼む
  4. 画面の広さ (nvim の左のファイルツリーも含めて) と、行き来の手間を比べる

-- 見ておくこと --
  - 横ペインのとき claude の画面は何桁になるか (狭いと読みにくくならないか)
  - ウィンドウのとき、claude が作業中の間に nvim を見ていられるか
  - ダブルクリックで開いたとき、カーソルがツリーにあっても正しく開くか
  - 開いた直後に claude 側へ戻る操作は自然か
EOF
}

write_config() {
  cat > "$base/open.sh" <<'EOF'
#!/usr/bin/env bash
# usage: open.sh PANE link=URI word=WORD cwd=DIR   (sketch from #64)
pane=$1 link=${2#link=} word=${3#word=} cwd=${4#cwd=}
line=
if [[ $link ]]; then
  case $link in http://*|https://*) exit 0 ;; esac
  [[ $link =~ ^(.*)\#L?([0-9]+)$ ]] && link=${BASH_REMATCH[1]} line=${BASH_REMATCH[2]}
  [[ $link == file://* ]] && { link=${link#file://}; printf -v link '%b' "${link//%/\\x}"; }
  path=$link
else
  [[ $word =~ ([A-Za-z0-9_./~+@-]+)(:([0-9]+))? ]] || exit 0
  path=${BASH_REMATCH[1]} line=${BASH_REMATCH[3]}
fi
[[ $path == /* ]] || path=$cwd/$path
[[ -f $path ]] || exit 0
# The server of this session only: another session's Neovim is not ours.
while read -r p sock; do
  [[ $sock ]] && nvim --server "$sock" --remote-expr 1 >/dev/null 2>&1 || continue
  nvim --server "$sock" --remote "$path"
  [[ $line ]] && nvim --server "$sock" --remote-send "<C-\\><C-N>:$line<CR>"
  tmux select-window -t "$p" \; select-pane -t "$p"
  exit 0
done < <(tmux list-panes -s -t "$pane" -F '#{pane_id} #{@nvim_server}')
tmux display-message "no nvim in this session"
EOF
  # Neovim registers its socket in a pane option so open.sh can find it.
  cat > "$base/nvim.sh" <<'EOF'
#!/usr/bin/env bash
exec nvim -c 'call system(["tmux","set-option","-p","-t",$TMUX_PANE,"@nvim_server",v:servername])' "$@"
EOF
  cat > "$base/tmux.conf" <<EOF
set -g history-limit 50000
set -g base-index 1
set -g renumber-windows on
set -g mouse on
set -g focus-events on
set -sg escape-time 10
set -gq allow-passthrough on
set -sq extended-keys on
set -asq terminal-features 'xterm*:extkeys:hyperlinks:RGB'
set -g set-clipboard on
set -g word-separators " \"'\`()[]<>{}|,;="
set -g status-right ' #{session_name} | C-b s: sessions '
set-environment -g CLAUDE_CODE_TMUX_TRUECOLOR 1
bind -n DoubleClick1Pane run-shell -t = "bash $base/open.sh #{pane_id} link=#{q:mouse_hyperlink} word=#{q:mouse_word} cwd=#{q:pane_current_path}"
bind -n M-MouseDown1Pane run-shell -t = "bash $base/open.sh #{pane_id} link=#{q:mouse_hyperlink} word=#{q:mouse_word} cwd=#{q:pane_current_path}"
EOF
  if infocmp tmux-256color >/dev/null 2>&1; then
    echo 'set -g default-terminal tmux-256color' >> "$base/tmux.conf"
  fi
}

dir=
if [[ -n ${1:-} ]]; then
  dir=$(cd "$1" && pwd) || die "no such directory: $1"
  git -C "$dir" rev-parse --git-dir >/dev/null || die "not a git repository git can read: $dir"
fi
mkdir -p "$base"
[[ -n $dir ]] || { make_practice; dir=$base/practice; }
write_guide
write_config

claude_cmd=${PROTO_CLAUDE-claude}
tag=$(printf %s "$dir" | cksum | cut -d ' ' -f 1)
win_s=window-layout-$tag
pane_s=pane-layout-$tag

if ! t has-session -t "$win_s" 2>/dev/null; then
  t new-session -d -s "$win_s" -n claude -c "$dir" -x 200 -y 50
  t send-keys -t "$win_s:claude" "$claude_cmd" Enter
  t new-window -d -t "$win_s:" -n nvim -c "$dir" "bash $base/nvim.sh ."
  t new-window -d -t "$win_s:" -n guide -c "$dir"
  t send-keys -t "$win_s:guide" "clear; cat $base/guide.txt" Enter
fi
if ! t has-session -t "$pane_s" 2>/dev/null; then
  t new-session -d -s "$pane_s" -n work -c "$dir" -x 200 -y 50
  t send-keys -t "$pane_s:work" "$claude_cmd" Enter
  t split-window -d -h -l 50% -t "$pane_s:work" -c "$dir" "bash $base/nvim.sh ."
fi
t source-file "$base/tmux.conf"
exec tmux -u -L "$sock" -f "$base/tmux.conf" attach -t "$win_s"
