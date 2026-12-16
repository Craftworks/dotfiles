#!/usr/bin/env bash
# PROTOTYPE, throwaway (issue #68): is lazygit, opened over the current tmux
# screen with one key, how changes get reviewed, staged and committed?
#
#   bash run.sh            on a practice repository with changes to review
#   bash run.sh DIRECTORY  on a real repository (commits there are real)
#   bash run.sh clean      end it and delete ~/.cache/tmux-prototype-68
#
# Nothing is installed: a pinned lazygit and two pinned Neovim plugins, Neogit
# (a viewer to compare with) and mini.diff (marks in the file being edited), are
# downloaded into that cache directory, checked against their sha256 and commit
# hashes. Only the Neovim instances started here load the plugins.
# tmux runs on a server of its own with a temporary config, so ~/.tmux.conf and
# other sessions are not touched.
# The script is self-contained: copy it to a server and run it there.
set -euo pipefail

base="$HOME/.cache/tmux-prototype-68"
sock=proto68
version=0.68.0
neogit_commit=d2e984a303db33cf8575201b6a96e29bf757bbcf
minidiff_commit=92385df93f81a0934e50c03615865041bc074b28

die() { echo "prototype: $*" >&2; exit 1; }
t() { tmux -u -L "$sock" -f "$base/tmux.conf" "$@"; }

command -v tmux >/dev/null || die "tmux is not installed (macOS: brew install tmux)"
command -v git >/dev/null || die "git is not installed"

if [[ ${1:-} == clean ]]; then
  tmux -L "$sock" kill-server 2>/dev/null || true
  rm -rf "$base"
  echo "prototype: cleaned up"
  exit
fi
[[ ${1:-} != -* ]] || die "usage: bash run.sh [DIRECTORY | clean]"
[[ -z ${TMUX:-} ]] || die "run this outside tmux"

fetch_lazygit() {
  [[ -x $base/bin/lazygit ]] && return
  local os arch sum got tmp
  os=$(uname -s | tr '[:upper:]' '[:lower:]')
  arch=$(uname -m)
  [[ $arch == aarch64 ]] && arch=arm64
  case ${os}_$arch in
    darwin_arm64)  sum=fe9fec74347dd42eb82d89c85ad0cfc8182b127d64ab1abc10168ae5c810862e ;;
    darwin_x86_64) sum=c1959acf74a07087eb5892a7064981a16b8438973723950a2936d6e76a3b1901 ;;
    linux_arm64)   sum=13b33efd07da18bb72728c794aafbcd5a5f6dd21ad427a235e4edf161660ccce ;;
    linux_x86_64)  sum=a6d8b2b1e193f5a51cd69d7f33009d38842e57740a38099deb0a2865cd7c58a4 ;;
    *) die "no lazygit pinned here for ${os}_$arch" ;;
  esac
  tmp=$(mktemp -d)
  echo "prototype: downloading lazygit $version"
  curl -fsSL -o "$tmp/lazygit.tar.gz" \
    "https://github.com/jesseduffield/lazygit/releases/download/v$version/lazygit_${version}_${os}_$arch.tar.gz"
  if command -v sha256sum >/dev/null; then got=$(sha256sum "$tmp/lazygit.tar.gz")
  else got=$(shasum -a 256 "$tmp/lazygit.tar.gz"); fi
  [[ ${got%% *} == "$sum" ]] || { rm -rf "$tmp"; die "sha256 mismatch for lazygit"; }
  mkdir -p "$base/bin"
  tar -xzf "$tmp/lazygit.tar.gz" -C "$tmp" lazygit
  mv "$tmp/lazygit" "$base/bin/lazygit"
  rm -rf "$tmp"
}

fetch_plugin() { # owner/repo commit
  local name=${1#*/} dest tmp
  dest=$base/$name-$2
  [[ -d $dest/lua ]] && return
  tmp=$(mktemp -d "$base/fetch.XXXXXX")
  echo "prototype: downloading $name ${2:0:10}"
  git -C "$tmp" init -q
  git -C "$tmp" fetch -q --depth 1 "https://github.com/$1" "$2"
  git -C "$tmp" checkout -q FETCH_HEAD
  mv "$tmp" "$dest"
}

# A small repository with the kinds of change a review meets: several hunks in
# one file, a new file, a deleted file, and a little history.
make_practice() {
  local repo=$base/practice i
  [[ -d $repo/.git ]] && return
  mkdir -p "$repo"
  (
    cd "$repo"
    git init -q
    git config user.name >/dev/null || git config user.name prototype
    git config user.email >/dev/null || git config user.email prototype@example.invalid
    git config commit.gpgsign false
    for i in $(seq 1 60); do echo "step_$i() { echo \"step $i\"; }"; done > steps.sh
    printf '# practice\n\nA repository to try lazygit on.\n' > README.md
    echo 'retries=3' > old.conf
    git add -A && git commit -qm "feat: add the first steps"
    echo 'timeout=30' > app.conf
    git add -A && git commit -qm "chore: add app.conf"
    echo 'Run `bash steps.sh`.' >> README.md
    git add -A && git commit -qm "docs: say how to run"

    sed -e 's/^step_3() .*/step_3() { echo "step 3, now logged" >\&2; }/' \
        -e 's/^step_30() .*/step_30() { echo "step 30"; sleep 1; }/' \
        -e 's/^step_55() .*/step_55() { rm -rf "$TMPDIR\/cache"; }/' steps.sh > steps.new
    mv steps.new steps.sh
    sed 's/timeout=30/timeout=300/' app.conf > app.new && mv app.new app.conf
    rm old.conf
    printf 'log() {\n  echo "$(date +%%T) $*" >&2\n}\n' > log.sh
  )
}

write_guide() {
  cat > "$base/guide.txt" <<'EOF'
== lazygit を試す ==   C-b g でこの画面の上に開き、q で閉じる
(C-b g は仮のキー。どのキーにするかは #70 で決める)

  移動          1〜5 でパネル、h l で隣のパネル、j k で上下、? でキー一覧
  差分を読む    ファイルを選ぶと右に表示。C-u C-d でスクロール、+ _ で画面の広さ
  ステージ      space でファイル単位、a で全部
  hunk/行単位   enter で差分の中へ → space。a で hunk と行を切り替え、esc で戻る
  コミット      c → メッセージ → enter (C はエディタで書く)
  取り消し      d (変更の破棄。確認が出る。差分の中で押すと hunk/行単位)
  エディタ      e でそのファイルを開く
  履歴          4 でコミット一覧、enter で中身

== neogit も試す ==   C-b G で開き、q で閉じる (中身は nvim)

  移動          j k、{ } で前後の hunk へ、? でキー一覧
  差分を読む    ファイルの行で Tab を押すと、その場に開く
  ステージ      s (ファイルや hunk の上で。V で行を選んでから s も)
  戻す・破棄    u でステージを戻す、x で破棄
  コミット      c c → メッセージ → Ctrl-c Ctrl-c (やめるのは Ctrl-c Ctrl-k)
  ファイルを開く  Enter

== エディタ内の差分 ==   work ウィンドウの nvim (と neogit から開いたファイル)

  変更した行の左にマークが付く (ステージ前の差分だけ。新規ファイルには付かない)
  Space o       差分をファイル内に開く / 閉じる (削除した行も出る)
  ]h [h         次 / 前の変更へ
  ghgh / gHgh   カーソルの hunk をステージ / 破棄

-- 試すこと (lazygit と neogit の両方で) --
  1. steps.sh の危ない変更 (step_55) を見つけ、それ以外の hunk だけステージする
  2. 残りを 2 つのコミットに分ける
  3. 危ない変更を破棄する
  4. claude に何か直させて、C-b g か C-b G で確認してコミットする
  5. 普段のリポジトリでも見る: bash run.sh <ディレクトリ> (コミットは本物になる)

  work (C-b 4): 左上 nvim / 左下 シェル / 右 claude
  ペイン: クリックか C-b 矢印で移動、C-b z で最大化 (もう一度で戻る)

  ウィンドウ: C-b 1〜4   切り離し: C-b d   後片付け: bash run.sh clean
  別のディレクトリで実行すると別のセッションになる (C-b s で行き来)
EOF
}

write_config() {
  mkdir -p "$base/config"
  cat > "$base/config/config.yml" <<'EOF'
# Keep lazygit off the network unless asked: no update check, no background fetch.
update:
  method: never
git:
  autoFetch: false
disableStartupPopups: true
# With no editor configured, lazygit runs vim, not git's default vi.
os:
  editPreset: nvim
EOF
  # Marks for unstaged changes in the file being edited, with an inline view of
  # the diff that Space o toggles.
  cat > "$base/marks.lua" <<'EOF'
vim.opt.runtimepath:prepend(vim.env.MINIDIFF_DIR)
local diff = require("mini.diff")
diff.setup({ view = { style = "sign" } })
vim.keymap.set("n", "<Space>o", function()
  -- Fails on buffers without a diff, such as the file tree.
  pcall(diff.toggle_overlay, 0)
end)
EOF
  {
    echo '#!/usr/bin/env bash'
    printf 'base=%q commit=%q\n' "$base" "$minidiff_commit"
    cat <<'EOF'
MINIDIFF_DIR="$base/mini.diff-$commit" MINIDIFF_LUA="$base/marks.lua" \
  exec nvim -c 'lua dofile(vim.env.MINIDIFF_LUA)' "$@"
EOF
  } > "$base/edit.sh"
  # Neogit takes over the popup's Neovim, and q on its status screen closes both.
  cat > "$base/neogit.lua" <<'EOF'
vim.opt.runtimepath:prepend(vim.env.NEOGIT_DIR)
vim.cmd("runtime plugin/neogit.lua")
require("neogit").setup({ kind = "replace" })
vim.api.nvim_create_autocmd("FileType", {
  pattern = "NeogitStatus",
  callback = function(ev)
    vim.schedule(function()
      vim.keymap.set("n", "q", "<cmd>qa<cr>", { buffer = ev.buf })
    end)
  end,
})
require("neogit").open()
EOF
  cat > "$base/tmux.conf" <<'EOF'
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
set -g status-right ' C-b g: lazygit  C-b G: neogit '
set-environment -g CLAUDE_CODE_TMUX_TRUECOLOR 1
EOF
  if infocmp tmux-256color >/dev/null 2>&1; then
    echo 'set -g default-terminal tmux-256color' >> "$base/tmux.conf"
  fi
  # popup.sh keeps lazygit's own config and state out of the home directory.
  {
    echo '#!/usr/bin/env bash'
    printf 'base=%q\n' "$base"
    cat <<'EOF'
CONFIG_DIR="$base/config" XDG_STATE_HOME="$base/state" exec "$base/bin/lazygit"
EOF
  } > "$base/popup.sh"
  printf 'bind g display-popup -E -w 95%% -h 95%% -d "#{pane_current_path}" "bash %q"\n' \
    "$base/popup.sh" >> "$base/tmux.conf"
  {
    echo '#!/usr/bin/env bash'
    printf 'base=%q commit=%q\n' "$base" "$neogit_commit"
    cat <<'EOF'
NEOGIT_DIR="$base/neogit-$commit" NEOGIT_LUA="$base/neogit.lua" \
  XDG_STATE_HOME="$base/nvim-state" \
  exec bash "$base/edit.sh" -c 'lua dofile(vim.env.NEOGIT_LUA)'
EOF
  } > "$base/neogit.sh"
  printf 'bind G display-popup -E -w 95%% -h 95%% -d "#{pane_current_path}" "bash %q"\n' \
    "$base/neogit.sh" >> "$base/tmux.conf"
}

window() { # name command
  t new-window -d -t "$session:" -n "$1" -c "$dir"
  t send-keys -t "$session:$1" "$2" Enter
}

# nvim top left, a shell below it, claude on the right.
work_window() {
  local nvim_pane claude_pane
  nvim_pane=$(t new-window -d -P -F '#{pane_id}' -t "$session:" -n work -c "$dir")
  claude_pane=$(t split-window -d -h -l 50% -P -F '#{pane_id}' -t "$nvim_pane" -c "$dir")
  t split-window -d -v -l 30% -t "$nvim_pane" -c "$dir"
  t send-keys -t "$nvim_pane" "bash $(printf %q "$base/edit.sh") ." Enter
  t send-keys -t "$claude_pane" "${PROTO_CLAUDE-claude}" Enter
}

dir=
if [[ -n ${1:-} ]]; then
  dir=$(cd "$1" && pwd) || die "no such directory: $1"
  git -C "$dir" rev-parse --git-dir >/dev/null || die "not a git repository git can read: $dir"
fi
mkdir -p "$base"
fetch_lazygit
fetch_plugin NeogitOrg/neogit "$neogit_commit"
fetch_plugin nvim-mini/mini.diff "$minidiff_commit"
[[ -n $dir ]] || { make_practice; dir=$base/practice; }
write_guide
write_config

# One session per directory, so that opening another leaves this one running.
session=$(basename "$dir" | tr -c 'A-Za-z0-9_\n-' _)-$(printf %s "$dir" | cksum | cut -d ' ' -f 1)
if ! t has-session -t "$session" 2>/dev/null; then
  t new-session -d -s "$session" -n guide -c "$dir" -x 200 -y 50
  t send-keys -t "$session:guide" "clear; cat $(printf %q "$base/guide.txt")" Enter
  window claude "${PROTO_CLAUDE-claude}"
  window shell 'git status --short'
  work_window
fi
t source-file "$base/tmux.conf"
exec tmux -u -L "$sock" -f "$base/tmux.conf" attach -t "$session"
