#!/usr/bin/env bash
# PROTOTYPE, throwaway (issue #67): plain tmux, or iTerm2's tmux -CC integration?
# The same windows both ways, on tmux servers of their own with a temporary
# config. Your ~/.tmux.conf and other tmux sessions are not touched.
#
#   bash run.sh plain [directory]   A: plain tmux inside iTerm2
#   bash run.sh cc [directory]      B: iTerm2 native windows and tabs (tmux -CC)
#   bash run.sh clean               end both and delete ~/.cache/tmux-prototype-67
#
# Before "cc" in full screen, turn on Settings > General > tmux >
# "Open tmux windows as tabs in the attaching window". Otherwise each tmux window
# becomes a full-screen window on its own desktop. iTerm2's placement is saved in
# the tmux session, so run "clean" after changing the setting.
#
# Running the same command again reattaches to what is still running.
# The script is self-contained: copy it to a server and run it there.
set -euo pipefail

base="$HOME/.cache/tmux-prototype-67"

die() { echo "prototype: $*" >&2; exit 1; }
usage() { sed -n '2,16p' "$0"; exit 1; }

mode=${1:-}
case $mode in
  plain|cc|clean) ;;
  *) usage ;;
esac

command -v tmux >/dev/null || die "tmux is not installed (macOS: brew install tmux)"

if [[ $mode == clean ]]; then
  for m in plain cc; do tmux -L "proto67-$m" kill-server 2>/dev/null || true; done
  rm -rf "$base"
  echo "prototype: cleaned up"
  exit
fi

[[ -z ${TMUX:-} ]] || die "run this outside tmux"
dir=$(cd "${2:-.}" && pwd) || die "no such directory: ${2:-}"
sock="proto67-$mode"
conf="$base/$mode.conf"
mkdir -p "$base"

write_config() {
  cat > "$conf" <<'EOF'
set -g history-limit 50000
set -g base-index 1
setw -g pane-base-index 1
set -g renumber-windows on
set -g mouse on
set -g focus-events on
set -sg escape-time 10
# What Claude Code asks for (Shift+Enter, notifications, progress bar).
set -gq allow-passthrough on
set -sq extended-keys on
set -asq terminal-features 'xterm*:extkeys:hyperlinks:RGB'
set -g set-clipboard on
bind '"' split-window -v -c '#{pane_current_path}'
bind % split-window -h -c '#{pane_current_path}'
# Claude Code limits itself to 256 colours inside tmux without this.
set-environment -g CLAUDE_CODE_TMUX_TRUECOLOR 1
EOF
  # Claude Code 2.1.348 does not notice -CC and starts its fullscreen renderer,
  # which does not work there (issue #65).
  if [[ $mode == cc ]]; then
    echo 'set-environment -g CLAUDE_CODE_DISABLE_ALTERNATE_SCREEN 1' >> "$conf"
  fi
  if infocmp tmux-256color >/dev/null 2>&1; then
    echo 'set -g default-terminal tmux-256color' >> "$conf"
  fi
  if command -v pbcopy >/dev/null; then
    echo "set -sq copy-command pbcopy" >> "$conf"
  fi
}

# A: double-click a path (or path:line) to open it in the "nvim" window. -CC
# cannot do this: iTerm2 draws the panes, so tmux mouse bindings never fire.
nvim_bin=$(command -v nvim || true)
[[ -n $nvim_bin ]] || { [[ -x $HOME/.local/bin/nvim ]] && nvim_bin=$HOME/.local/bin/nvim; }

write_opener() {
  {
    echo '#!/usr/bin/env bash'
    printf 'nvim=%q sock=%q\n' "$nvim_bin" "$base/nvim.sock"
    cat <<'EOF'
# usage: open.sh PANE link=URI word=WORD cwd=DIR  (clicked text is untrusted)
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
if "$nvim" --server "$sock" --remote-expr 1 >/dev/null 2>&1; then
  "$nvim" --server "$sock" --remote "$path"
  [[ $line ]] && "$nvim" --server "$sock" --remote-send "<C-\\><C-N>:$line<CR>"
  tmux select-window -t proto:nvim
else
  tmux new-window -t proto: -n nvim "$(printf '%q ' "$nvim" --listen "$sock" ${line:++$line} "$path")"
fi
EOF
  } > "$base/open.sh"
  cat >> "$conf" <<'EOF'
set -g word-separators " \"'`()[]<>{}|,;="
EOF
  local run="run-shell -t = \"bash '$base/open.sh' #{pane_id} link=#{q:mouse_hyperlink} word=#{q:mouse_word} cwd=#{q:pane_current_path}\""
  echo "bind -n DoubleClick1Pane $run" >> "$conf"
  echo "bind -n M-MouseDown1Pane $run" >> "$conf"
}

write_guide() {
  cat > "$base/plain.txt" <<'EOF'
== A: 素の tmux ==   prefix は C-b（このプロトタイプだけの仮の値）

  ウィンドウ切り替え   C-b 1〜4 / C-b n, p / 下のステータス行をクリック
  ペイン分割           C-b % (左右)  C-b " (上下)  C-b 矢印で移動  C-b z で最大化
  スクロール           ホイール、または C-b [ （q で戻る）
  コピー               ドラッグ。iTerm2 本来の選択は Option + ドラッグ
  切り離し             C-b d  → 同じコマンドをもう一度実行すると戻る
  ファイルを開く       claude の出力のパス（path:行）をダブルクリック → nvim ウィンドウ
EOF
  cat > "$base/cc.txt" <<'EOF'
== B: iTerm2 の tmux -CC ==   tmux のウィンドウが iTerm2 のタブになる

  ウィンドウ切り替え   いつもの iTerm2 のタブ切り替え（⌘⇧[ ] や ⌘数字）
  ウィンドウ追加       メニュー Shell > tmux から（⌘T との違いも見る）
  ペイン分割           いつもの iTerm2 の分割（⌘D / ⌘⇧D）
  スクロール・コピー   iTerm2 そのまま（⌘F で検索、⌘C）
  切り離し             Shell > tmux > Detach、または元のタブで esc
  注意                 タブを閉じると tmux のウィンドウも終了する
  できないこと         パスをダブルクリックして nvim で開く（素の tmux のみ）

  全画面では、先に Settings > General > tmux で次をオンにする
    "Open tmux windows as tabs in the attaching window"
  オフだと tmux のウィンドウがそれぞれ別のデスクトップに開く。
  設定を変えたら bash run.sh clean してから開き直す（配置が tmux 側に残るため）
EOF
  cat > "$base/common.txt" <<'EOF'

-- 両方で同じことを試す --
  1. git → claude → server を何度も行き来する
  2. claude に長い出力を出させ、遡る・検索する・コピーする
  3. claude で Shift+Enter、応答待ちの通知、画面の乱れ
  4. claude の出力の URL とファイルパスをクリックする
  5. iTerm2 を ⌘Q で終了して起動し直し、同じコマンドで戻る
  6. SSH 先でも実行し、接続を切って（Wi-Fi を切るなど）戻る

  後片付け: bash run.sh clean
EOF
  cat "$base/$mode.txt" "$base/common.txt" > "$base/guide-$mode.txt"
}

t() { tmux -u -L "$sock" -f "$conf" "$@"; }

# A window that keeps its shell after the command ends.
window() { # name command
  t new-window -d -t proto: -n "$1" -c "$dir"
  t send-keys -t "proto:$1" "$2" Enter
}

write_config
if [[ $mode == plain && -n $nvim_bin ]]; then write_opener; fi
write_guide

if ! t has-session -t proto 2>/dev/null; then
  t new-session -d -s proto -n guide -c "$dir" -x 200 -y 50
  t send-keys -t proto:guide "clear; cat '$base/guide-$mode.txt'" Enter
  window git 'git status && git diff --stat'
  window claude "${PROTO_CLAUDE-claude}"
  window server 'while true; do date "+%H:%M:%S still running"; sleep 2; done'
  if [[ $mode == plain && -n $nvim_bin ]]; then
    window nvim "$(printf '%q ' "$nvim_bin" --listen "$base/nvim.sock")"
  fi
fi

if [[ $mode == cc ]]; then
  exec tmux -u -L "$sock" -f "$conf" -CC attach -t proto
fi
exec tmux -u -L "$sock" -f "$conf" attach -t proto
