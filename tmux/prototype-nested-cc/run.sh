#!/usr/bin/env bash
# PROTOTYPE, throwaway (issues #67/#69): does the nested layout work?
#
#   craft (iTerm2, full screen)
#     -CC --> conduct's tmux server for a project   (outer; tmux window = iTerm2 tab)
#               [1] conduct   shell
#               [2] audit     stands in for: ssh to the audit agent
#               [3] verify    stands in for: ssh to the verify agent
#               [4] impl      attaches to the implementation agent's plain tmux (inner)
#                               editor (nvim) | claude, shell below the editor
#
#   bash run.sh               start two projects (alpha, beta), detached
#   bash run.sh attach alpha  from iTerm2, outside tmux: tmux -CC to that project
#   bash run.sh clean         end everything and delete ~/.cache/tmux-prototype-nested-cc
#
# No macOS users and no ssh: the three roles are separate tmux servers of one
# user (sockets ncc-conduct-<project>, ncc-agent-<project>), so nothing on the
# machine is changed. The ssh hops are not part of what is tested here: the
# questions are about -CC outside, a plain tmux inside, and Claude Code and the
# clicks of #64/#69 in that inner tmux. ~/.tmux.conf and other sessions are not
# touched. Neovim uses your normal config.
set -euo pipefail

base="$HOME/.cache/tmux-prototype-nested-cc"
projects=(alpha beta)

die() { echo "prototype: $*" >&2; exit 1; }
outer() { local p=$1; shift; tmux -u -L "ncc-conduct-$p" -f "$base/outer.conf" "$@"; }
inner() { local p=$1; shift; tmux -u -L "ncc-agent-$p" -f "$base/inner.conf" "$@"; }

command -v tmux >/dev/null || die "tmux is not installed (macOS: brew install tmux)"
command -v nvim >/dev/null || die "nvim is not installed"
command -v git >/dev/null || die "git is not installed"
[[ -z ${TMUX:-} ]] || die "run this outside tmux"

clean() {
  local p
  for p in "${projects[@]}"; do
    tmux -L "ncc-conduct-$p" kill-server 2>/dev/null || true
    tmux -L "ncc-agent-$p" kill-server 2>/dev/null || true
  done
  rm -rf "$base"
}

case ${1:-} in
  clean) clean; echo "prototype: cleaned up"; exit ;;
  attach)
    p=${2:-}; [[ -n $p ]] || die "usage: bash run.sh attach PROJECT"
    outer "$p" has-session -t "$p" 2>/dev/null || die "not running: start it with bash run.sh"
    exec tmux -u -L "ncc-conduct-$p" -f "$base/outer.conf" -CC attach -t "$p" ;;
  "") ;;
  *) die "usage: bash run.sh [attach PROJECT | clean]" ;;
esac

make_practice() { # name
  local repo=$base/$1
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
PY
    printf 'timeout=30\nretries=3\n' > app.conf
    printf '# %s\n\nsrc/app.py reads app.conf.\n' "$1" > README.md
    git add -A && git commit -qm "feat: first version"
  )
}

write_files() {
  # The click of #64: a double-click on a path opens it in this project's nvim.
  cat > "$base/open.sh" <<'EOF'
#!/usr/bin/env bash
# usage: open.sh PANE link=URI word=WORD cwd=DIR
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
while read -r p sock; do
  [[ $sock ]] && nvim --server "$sock" --remote-expr 1 >/dev/null 2>&1 || continue
  nvim --server "$sock" --remote "$path"
  [[ $line ]] && nvim --server "$sock" --remote-send "<C-\\><C-N>:$line<CR>"
  tmux select-window -t "$p" \; select-pane -t "$p"
  exit 0
done < <(tmux list-panes -s -t "$pane" -F '#{pane_id} #{@nvim_server}')
tmux display-message "no nvim in this session"
EOF
  cat > "$base/nvim.sh" <<'EOF'
#!/usr/bin/env bash
exec nvim -c 'call system(["tmux","set-option","-p","-t",$TMUX_PANE,"@nvim_server",v:servername])' "$@"
EOF
  # Outer: conduct's tmux. Under -CC iTerm2 draws it, so it stays almost empty.
  cat > "$base/outer.conf" <<'EOF'
set -g base-index 1
set -g renumber-windows on
set -g history-limit 50000
EOF
  # Inner: the implementation agent's plain tmux. Same settings as the earlier
  # prototype (#69) plus the settings Claude Code needs (#65).
  cat > "$base/inner.conf" <<EOF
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
set -g status-right ' inner tmux (agent) '
set-environment -g CLAUDE_CODE_TMUX_TRUECOLOR 1
bind -n DoubleClick1Pane run-shell -t = "bash $base/open.sh #{pane_id} link=#{q:mouse_hyperlink} word=#{q:mouse_word} cwd=#{q:pane_current_path}"
bind -n M-MouseDown1Pane run-shell -t = "bash $base/open.sh #{pane_id} link=#{q:mouse_hyperlink} word=#{q:mouse_word} cwd=#{q:pane_current_path}"
EOF
  if infocmp tmux-256color >/dev/null 2>&1; then
    echo 'set -g default-terminal tmux-256color' >> "$base/inner.conf"
  fi
  cat > "$base/guide.txt" <<'EOF'
== 入れ子の確認 ==   (アタッチ: iTerm2 で bash run.sh attach alpha)

  外側 (-CC)   conduct の tmux。ウィンドウ = iTerm2 のタブ。このタブ [1] は conduct のシェル
  タブ [2] audit / [3] verify   ssh 先の代わりの素のシェル
  タブ [4] impl                 実装エージェント側の素の tmux (内側)。左上 nvim / 左下 シェル / 右 claude

-- 試すこと (タブ [4] で) --
  1. 右ペインの claude が fullscreen で起動する。幅は何桁か (110 未満だとシングルクリックの横表示は出ない)
  2. claude に「src/app.py の parse を直して」と頼み、返事の src/app.py:3 などを
       a. 1 回クリック   -> claude 自身の横表示 (fullscreen, 幅 110 以上)
       b. ダブルクリック -> 左上の nvim で開く (カーソルがファイルツリーにあっても)
  3. 内側の tmux のキー (C-b 矢印、C-b z) が外側に邪魔されないか。ペインのクリック移動もできるか
  4. 内側にウィンドウを足す: C-b c (並列エージェント用)。足したウィンドウの扱い
  5. iTerm2 のウィンドウを閉じる / 接続を切る (detach) -> もう一度 bash run.sh attach alpha で戻れるか、
     claude は走り続けているか
  6. 2 つ目のプロジェクト: 別のタブか別ウィンドウで bash run.sh attach beta
       iTerm2 の設定 General > tmux の「Open tmux windows as tabs in the attaching window」を
       オン/オフで比べ、ウィンドウが何枚になるか、全画面でタブとして切り替えられるか見る

  後片付け: bash run.sh clean
EOF
}

mkdir -p "$base"
write_files
claude_cmd=${PROTO_CLAUDE-claude}
for p in "${projects[@]}"; do
  make_practice "$p"
  dir=$base/$p
  if ! inner "$p" has-session -t agent 2>/dev/null; then
    inner "$p" new-session -d -s agent -n work -c "$dir" -x 200 -y 50
    nv=$(inner "$p" list-panes -t agent:work -F '#{pane_id}' | head -1)
    cl=$(inner "$p" split-window -d -h -l 50% -P -F '#{pane_id}' -t "$nv" -c "$dir")
    inner "$p" split-window -d -v -l 30% -t "$nv" -c "$dir"
    inner "$p" send-keys -t "$nv" "bash $base/nvim.sh ." Enter
    inner "$p" send-keys -t "$cl" "$claude_cmd" Enter
  fi
  if ! outer "$p" has-session -t "$p" 2>/dev/null; then
    outer "$p" new-session -d -s "$p" -n conduct -c "$HOME" -x 200 -y 50
    outer "$p" send-keys -t "$p:conduct" "clear; cat $base/guide.txt" Enter
    outer "$p" new-window -d -t "$p:" -n audit -c "$HOME"
    outer "$p" new-window -d -t "$p:" -n verify -c "$HOME"
    outer "$p" new-window -d -t "$p:" -n impl -c "$HOME" \
      "env -u TMUX tmux -u -L ncc-agent-$p -f $base/inner.conf attach -t agent"
  fi
done
echo "prototype: started ${projects[*]}"
echo "  from iTerm2 (outside tmux):  bash $0 attach alpha"
echo "  end it:                      bash $0 clean"
