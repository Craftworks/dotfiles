#!/usr/bin/env bats
# Loads the whole nvim/init.vim with profile local in a real Vim and a real
# Neovim, the ones on the developer's PATH (each test is skipped without its
# editor), with a stand-in for vim-plug and one for all the plugins. That every
# plugin is pinned is read from the file, so no editor is needed for it.

setup() {
  load helpers
  REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TEST_HOME="$BATS_TEST_TMPDIR/home"
  STUBS="$BATS_TEST_TMPDIR/stubs"
  mkdir -p "$TEST_HOME" "$STUBS/autoload" "$STUBS/colors" "$STUBS/lua/nvim-tree"
  # Vim's ~ has no symlinks, and macOS's temporary directory is behind one.
  TEST_HOME="$(cd "$TEST_HOME" && pwd -P)"
  echo local > "$TEST_HOME/.dotfiles-profile"

  # Stands in for vim-plug: every plugin is on disk, in the same directory.
  cat > "$STUBS/autoload/plug.vim" <<STUB
function! plug#begin() abort
  let g:plugs = {}
  command! -nargs=+ Plug call s:add(<args>)
endfunction
function! s:add(repo, ...) abort
  let name = get(get(a:000, 0, {}), 'as', fnamemodify(a:repo, ':t'))
  let g:plugs[name] = {'dir': '$STUBS/'}
endfunction
function! plug#end() abort
endfunction
STUB
  # The parts of the plugins that run while the config loads and at :quit.
  echo "let g:colors_name = 'nord'" > "$STUBS/colors/nord.vim"
  echo 'return { tree = { is_visible = function() return false end } }' > "$STUBS/lua/nvim-tree/api.lua"
  local module
  for module in nvim-tree/init mini.diff neogit; do
    module="$STUBS/lua/${module//.//}.lua"
    mkdir -p "${module%/*}"
    echo 'return { setup = function() end }' > "$module"
  done
}

# load_config <editor> [<option>...] — loads the config without a terminal and
# fails unless the editor exits 0 and shows no message. The snippets directory
# ends up in $output.
load_config() {
  cat > "$BATS_TEST_TMPDIR/check.vim" <<VIM
call writefile(split(execute('messages'), "\n"), '$BATS_TEST_TMPDIR/messages')
call writefile([g:neosnippet#snippets_directory], '$BATS_TEST_TMPDIR/directory')
qall!
VIM
  run time_limited env -i HOME="$TEST_HOME" PATH=/usr/bin:/bin \
    "$@" -i NONE -es --cmd "set runtimepath^=$STUBS" \
    -u "$REPO/nvim/init.vim" -S "$BATS_TEST_TMPDIR/check.vim" </dev/null
  # Vim keeps its maintainer's line in the messages.
  output="$output$(sed '/^Messages maintainer:/d' "$BATS_TEST_TMPDIR/messages")"
  [ "$status" -eq 0 ] && [ -z "$output" ] || {
    echo "$1 exit $status: $output" >&2
    return 1
  }
  output="$(cat "$BATS_TEST_TMPDIR/directory")"
}

@test "in Vim the config loads without errors, and personal snippets are in ~/.vim" {
  local vim
  vim="$(command -v vim)" || skip 'no vim on PATH'
  "$vim" --version </dev/null | grep -qF +eval || skip 'this vim has no +eval'

  load_config "$vim" -N

  [ "$output" = "$TEST_HOME/.vim/snippets" ]
  [ ! -e "$TEST_HOME/.vim" ]
}

@test "in Neovim the config loads without errors, and personal snippets are in its config directory" {
  local nvim
  nvim="$(command -v nvim)" || skip 'no nvim on PATH'

  load_config "$nvim"

  [ "$output" = "$TEST_HOME/.config/nvim/snippets" ]
  [ ! -e "$TEST_HOME/.config/nvim/snippets" ]
}

@test "every plugin is pinned to a full commit hash" {
  local plugs unpinned
  plugs="$(grep -E '^[^"]*\<Plug[[:space:]]' "$REPO/nvim/init.vim")"

  unpinned="$(grep -vE "'commit': '[0-9a-f]{40}'" <<<"$plugs")" || true

  [ -z "$unpinned" ] || {
    printf 'Plug lines without a 40-digit commit:\n%s\n' "$unpinned" >&2
    return 1
  }
}
