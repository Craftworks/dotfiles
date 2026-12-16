#!/usr/bin/env bash
# PROTOTYPE, throwaway (issue #47): which file explorer do we adopt?
# Three explorers on the same sample repo, without touching your Neovim setup.
# Everything it downloads or creates is under ~/.cache/nvim-explorer-prototype.
#
#   run.sh a|b|c [--icons] [--neovide] [directory]
#       a = nvim-tree.lua   b = neo-tree.nvim   c = snacks.nvim explorer
#   run.sh poke    change the sample repo from outside (run it while one is open)
#   run.sh bench   startup time of each, headless
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
base="$HOME/.cache/nvim-explorer-prototype"
sample="$base/sample"

die() { echo "prototype: $*" >&2; exit 1; }
pin() { sed -n "s/^$1='\(.*\)'$/\1/p" "$repo/install-pins.env"; }

find_nvim() {
  local version arch name
  version=$(pin NVIM_VERSION)
  nvim="$HOME/.local/bin/nvim"
  if [[ -x $nvim && $("$nvim" --version | head -1) == "NVIM $version" ]]; then return; fi
  arch=$(uname -m)
  [[ $(sysctl -n sysctl.proc_translated 2>/dev/null) == 1 ]] && arch=arm64
  name="nvim-macos-$arch"
  nvim="$base/$name/bin/nvim"
  [[ -x $nvim ]] && return
  curl -fL -o "$base/$name.tar.gz" \
    "https://github.com/neovim/neovim/releases/download/$version/$name.tar.gz"
  echo "$(pin "NVIM_SHA256_macos_$arch")  $base/$name.tar.gz" | shasum -a 256 -c - >/dev/null
  tar xzf "$base/$name.tar.gz" -C "$base"
}

fetch() { # owner/name commit
  local dir="$base/plugins/${1#*/}"
  if [[ ! -d $dir ]]; then
    git clone -q --filter=blob:none "https://github.com/$1.git" "$dir"
  fi
  git -C "$dir" -c advice.detachedHead=false checkout -q "$2"
}

fetch_plugins() {
  mkdir -p "$base/plugins"
  fetch nvim-tree/nvim-tree.lua 017a2e40d926b3a7f6683400696d53a0fdd23a54
  fetch nvim-neo-tree/neo-tree.nvim 0375b1b63cf86310840abe85cd55aa2a4317bba3
  fetch folke/snacks.nvim c3c86b1f7bd0b5da81f04d6a36b137ae50f2f44e
  fetch nvim-lua/plenary.nvim 74b06c6c75e4eeb3108ec01852001636d85a932b
  fetch MunifTanjim/nui.nvim 10fc361835c856ba4233ef5ea135b919bf3dce97
  fetch nvim-tree/nvim-web-devicons a4ae0b8c865d28e45eb364168ec0548cc54ab82b
  fetch tomasr/molokai c67bdfcdb31415aa0ade7f8c003261700a885476
}

# A repo with every state the tree has to show.
make_sample() {
  rm -rf "$sample"
  mkdir -p "$sample"/{bin,docs,lib/App/Controller,t,logs}
  (
    cd "$sample"
    git init -q -b main
    git config user.name prototype
    git config user.email prototype@example.invalid
    git config commit.gpgsign false
    printf '*.log\nlogs/\n' > .gitignore
    printf '# sample\n\nOpen lib/App/Controller/UserAccountSettings.pm and watch the tree.\n' > README.md
    printf '#!/usr/bin/env perl\nuse strict;\nuse App;\nApp->run;\n' > bin/app.pl
    printf 'package App;\nuse strict;\nsub run { 1 }\n1;\n' > lib/App.pm
    printf 'package App::Controller::Root;\n1;\n' > lib/App/Controller/Root.pm
    printf 'package App::Controller::UserAccountSettings;\n1;\n' \
      > lib/App/Controller/UserAccountSettings.pm
    printf 'use Test::More;\nok 1;\ndone_testing;\n' > t/basic.t
    echo '設計メモ' > docs/設計メモ.md
    echo 'old notes' > docs/obsolete.md
    git add -A
    git commit -qm init

    echo 'sub changed { 1 }' >> lib/App.pm             # modified
    echo '# staged change' >> bin/app.pl; git add bin/app.pl  # staged
    echo '1;' > lib/App/Controller/New.pm              # untracked
    rm docs/obsolete.md                                # deleted
    echo noise > logs/app.log                          # ignored
  )
}

poke() {
  [[ -d $sample ]] || die "open a, b or c first"
  cd "$sample"
  echo '# changed outside Neovim' >> t/basic.t
  echo 'created outside Neovim' > "docs/added-$(date +%H%M%S).md"
  git status --short
}

nvim_env() { # variant
  local x="$base/xdg/$1"
  mkdir -p "$x"/{config,data/nvim,state/nvim,cache/nvim}
  export XDG_CONFIG_HOME="$x/config" XDG_DATA_HOME="$x/data" \
    XDG_STATE_HOME="$x/state" XDG_CACHE_HOME="$x/cache"
  export PROTO_VARIANT="$1" PROTO_BASE="$base" PROTO_REPO="$repo"
}

bench() {
  make_sample
  cd "$sample"
  local v i times log="$base/startup.log"
  for v in none a b c; do
    times=()
    for i in $(seq 11); do
      rm -f "$log"
      (
        nvim_env "$v"
        "$nvim" --headless -u "$here/init.lua" --startuptime "$log" README.md +qa >/dev/null 2>&1
      )
      times+=("$(awk '/NVIM STARTED/ {print $1; exit}' "$log")")
    done
    printf '%-5s median of 11: %s ms\n' "$v" "$(printf '%s\n' "${times[@]}" | sort -n | sed -n 6p)"
  done
}

[[ $(uname) == Darwin ]] || die "macOS only"
mkdir -p "$base"
cmd=${1:-}
case $cmd in
  poke) poke; exit ;;
  a|b|c|bench) ;;
  *) sed -n '2,10p' "$0"; exit 1 ;;
esac
shift

find_nvim
fetch_plugins
if [[ $cmd == bench ]]; then bench; exit; fi

icons=0 gui=0 dir=
for arg in "$@"; do
  case $arg in
    --icons) icons=1 ;;
    --neovide) gui=1 ;;
    -*) die "unknown option $arg" ;;
    *) dir=$arg ;;
  esac
done
if [[ -z $dir ]]; then
  make_sample
  dir=$sample
fi

cd "$dir"
files=()
[[ -f README.md ]] && files=(README.md)
nvim_env "$cmd"
export PROTO_ICONS=$icons
if ((gui)); then
  neovide=/Applications/Neovide.app/Contents/MacOS/neovide
  [[ -x $neovide ]] || die "Neovide is not in /Applications"
  exec "$neovide" --no-fork --neovim-bin "$nvim" -- -u "$here/init.lua" ${files[@]+"${files[@]}"}
fi
exec "$nvim" -u "$here/init.lua" ${files[@]+"${files[@]}"}
