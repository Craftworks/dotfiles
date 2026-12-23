#!/usr/bin/env bats
# Loads nvim/tabline.lua without plugins in a real headless Neovim, the one on
# the developer's PATH (skipped when missing), with a stand-in for the tree's
# window. Checks the tab line as it is drawn on the screen, and which
# configurations get it.

setup() {
  load helpers
  REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  NVIM_BIN="$(command -v nvim || true)"
  TEST_HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$TEST_HOME/work"
}

# run_nvim [<Neovim argument>...] — runs the script on stdin after startup, by
# default with tabline.lua alone. The script appends to `out`; the lines end up
# in $output. Any other message fails the test.
run_nvim() {
  [ -n "$NVIM_BIN" ] || skip 'no nvim on PATH'
  [ "$#" -gt 0 ] || set -- -u NONE -c "source $REPO/nvim/tabline.lua"
  {
    cat <<'VIM'
set hidden showtabline=2
let out = []
" Opens the stand-in for the tree on the left, with the cursor in it.
function! Tree() abort
  topleft vertical 18new
  setlocal buftype=nofile filetype=NvimTree
  silent file NvimTree_1
endfunction
" The tab line on the screen, without the blanks and the X at its end.
function! TabLine() abort
  redraw!
  return substitute(join(map(range(1, &columns), 'screenstring(1, v:val)'), ''), ' \+X\?$', '', '')
endfunction
" Draws the line with each of the tabs selected in turn, then does the same with
" the default one. Returns the first cell that differs, in text or colour, for
" each tab where there is one. Leaves the default line on. Not counted: where the
" default one draws the X over the right half of a character, ours has a blank
" instead of the left half.
function! DifferencesFromDefault(tabs) abort
  let our_line = &tabline
  let drawn = {}
  " The first call of this function resets the highlights on the screen.
  call nvim__inspect_cell(1, 0, 0)
  for line in [our_line, '']
    let &tabline = line
    for tab in a:tabs
      execute 'tabnext' tab
      redraw!
      let drawn[line . tab] = map(range(&columns), 'string(nvim__inspect_cell(1, 0, v:val)[:1])')
    endfor
  endfor
  let differences = []
  for tab in a:tabs
    for column in range(&columns)
      let [ours, default] = [drawn[our_line . tab][column], drawn[tab][column]]
      let halved = column == &columns - 2 && strdisplaywidth(eval(default)[0]) == 2
      if ours !=# default && !halved
        call add(differences, printf('tab %d cell %d: %s, default %s', tab, column, ours, default))
        break
      endif
    endfor
  endfor
  return differences
endfunction
VIM
    cat
    echo "call writefile(out, '$BATS_TEST_TMPDIR/out')"
    echo 'qall!'
  } > "$BATS_TEST_TMPDIR/check.vim"

  cd "$TEST_HOME/work" || return 1
  run time_limited env -i HOME="$TEST_HOME" PATH=/usr/bin:/bin \
    "$NVIM_BIN" --headless -i NONE -n \
    "$@" -c "source $BATS_TEST_TMPDIR/check.vim" </dev/null
  [ "$status" -eq 0 ] && [ -z "$output" ] || {
    echo "nvim exit $status: $output" >&2
    return 1
  }
  output="$(cat "$BATS_TEST_TMPDIR/out")"
}

# assert_lines <expected output> — compares all of $output.
assert_lines() {
  [ "$output" = "$1" ] || {
    printf -- '--- expected ---\n%s\n--- output ---\n%s\n' "$1" "$output"
    return 1
  }
}

@test "cursor in the tree: the tab has its file's name, selected or not" {
  run_nvim <<'VIM'
edit src/app/one.txt
call Tree()
tabnew two.txt
call add(out, TabLine())
tabfirst
call add(out, TabLine())
VIM
  assert_lines ' 2 s/a/one.txt  two.txt
 2 s/a/one.txt  two.txt'
}

@test "cursor in the tree: the file window used before it wins over the first" {
  run_nvim <<'VIM'
edit one.txt
rightbelow vsplit two.txt
call Tree()
call add(out, TabLine())
wincmd t
2wincmd w
wincmd t
call add(out, TabLine())
VIM
  assert_lines ' 3 two.txt
 3 one.txt'
}

@test "cursor in the tree: a help window used before it is passed over for a file" {
  run_nvim <<'VIM'
edit one.txt
rightbelow vsplit two.txt
help
call Tree()
call add(out, TabLine())
VIM
  assert_lines ' 4 one.txt'
}

@test "cursor in the tree: without a file window the tab has the tree's name" {
  run_nvim <<'VIM'
call Tree()
only
call add(out, TabLine())
help
wincmd p
call add(out, TabLine())
VIM
  assert_lines ' NvimTree_1
 2 NvimTree_1'
}

@test "a current window that is not the tree names the tab" {
  run_nvim <<'VIM'
edit one.txt
call Tree()
help
call add(out, TabLine())
VIM
  assert_lines ' 3 help.txt'
}

@test "cursor in the tree: a modified buffer, an unnamed one and a % in the name" {
  run_nvim <<'VIM'
call Tree()
call add(out, TabLine())
wincmd p
call setline(1, 'changed')
wincmd p
call add(out, TabLine())
wincmd p
execute 'edit' fnameescape('100%d%%<b.txt')
wincmd p
call add(out, TabLine())
VIM
  assert_lines ' 2 [No Name]
 2+ [No Name]
 2 100%d%%<b.txt'
}

@test "without a tree the line is drawn as the default one, colours included" {
  run_nvim <<'VIM'
highlight TabLine gui=NONE guifg=#000001 guibg=#000002
highlight TabLineSel gui=NONE guifg=#000003 guibg=#000004
highlight TabLineFill gui=NONE guifg=#000005 guibg=#000006
highlight Title gui=bold guifg=#000007
edit src/app/one.txt
vsplit
call setline(1, 'changed')
tabnew
let popup = {'relative': 'editor', 'row': 3, 'col': 3, 'width': 9, 'height': 2}
call nvim_open_win(nvim_create_buf(v:false, v:true), v:false, popup)
call nvim_open_win(nvim_create_buf(v:false, v:true), v:false, extend({'focusable': v:false}, popup))
call nvim_open_win(nvim_create_buf(v:false, v:true), v:false, extend({'hide': v:true}, popup))
tabnew
copen
tabnew a_long_directory_name/a_file_with_a_name_that_is_too_long.txt
tabnew 日本語の長い名前のファイル.txt
tabnew
setlocal buftype=nofile
call add(out, TabLine())
" Without the popups' tab, where the screen has more than the tab line.
call extend(out, DifferencesFromDefault([1, 3, 4, 5, 6]))
VIM
  local line=' 2+ /one.txt  2 [No Name]  2 fix List]  oo_long.txt  ァイル.txt  [Scratch]'
  assert_lines "$line"
}

@test "with any number of tabs, fitting or not, the line is drawn as the default one" {
  run_nvim <<'VIM'
highlight TabLine gui=NONE guifg=#000001 guibg=#000002
highlight TabLineSel gui=NONE guifg=#000003 guibg=#000004
highlight TabLineFill gui=NONE guifg=#000005 guibg=#000006
highlight Title gui=bold guifg=#000007
let our_line = &tabline
function! Compare(tabs) abort
  for width in range(80, 95)
    let &columns = width
    let &tabline = g:our_line
    for difference in DifferencesFromDefault(a:tabs)
      call add(g:out, printf('%d tabs, %d columns, %s', tabpagenr('$'), width, difference))
    endfor
  endfor
endfunction
let names = ['b', 'a_file_with_a_name_that_is_too_long', "日本語の長い名前カ\u3099キ\u3099ク\u3099"]
" Among the widths are some that cut the last tab in its window count, in its
" name and inside a character.
for tabs in range(1, 20)
  if tabs > 1
    execute '$tabnew' tabs . names[tabs % 3]
  endif
  if tabs % 2 == 0
    vsplit
    call setline(1, 'changed')
  endif
  call Compare([1, tabs])
endfor
VIM
  assert_lines ''
}

@test "with the mouse on, a click selects a tab and the X closes the current one" {
  run_nvim <<'VIM'
set mouse=a
edit one.txt
tabnew two.txt
tabnew three.txt
function! Click(column) abort
  redraw!
  call nvim_input_mouse('left', 'press', '', 0, 0, a:column)
  call feedkeys(getcharstr(), 'x')
  call add(g:out, tabpagenr() . ' of ' . tabpagenr('$'))
endfunction
call Click(3)
call Click(12)
call Click(&columns - 1)
for i in range(3, 16)
  execute '$tabnew a_file_with_a_long_name' . i
endfor
call Click(75)
call Click(&columns - 1)
VIM
  assert_lines '1 of 3
2 of 3
2 of 2
13 of 16
13 of 15'
}

@test "tree.lua turns the tab line on, from its own directory" {
  local stub="$BATS_TEST_TMPDIR/nvim-tree"
  mkdir -p "$stub/lua/nvim-tree"
  echo 'return { setup = function() end }' > "$stub/lua/nvim-tree.lua"
  echo 'return {}' > "$stub/lua/nvim-tree/api.lua"
  run_nvim -u NONE --cmd "set runtimepath^=$stub" -c "source $REPO/nvim/tree.lua" <<'VIM'
edit one.txt
call Tree()
call add(out, TabLine())
VIM
  assert_lines ' 2 one.txt'
}

@test "Neovim with profile portable keeps the default tab line" {
  echo portable > "$TEST_HOME/.dotfiles-profile"
  run_nvim -u "$REPO/nvim/init.vim" <<'VIM'
edit one.txt
call Tree()
call add(out, '[' . &tabline . ']' . TabLine())
VIM
  assert_lines '[] 2 NvimTree_1'
}

@test "Vim keeps the default tab line, also with the plugins there" {
  local vim_bin autoload="$TEST_HOME/.vim/autoload"
  vim_bin="$(command -v vim || true)"
  [ -n "$vim_bin" ] || skip 'no vim on PATH'
  echo local > "$TEST_HOME/.dotfiles-profile"
  # Stands in for vim-plug with no plugin missing, and for colors.vim's scheme.
  mkdir -p "$autoload" "$TEST_HOME/nord-vim/colors"
  cat > "$autoload/plug.vim" <<'VIM'
function! plug#begin(...) abort
  let g:plugs = {'nord-vim': {'dir': $HOME . '/nord-vim/'}}
  command! -nargs=* Plug let g:stub_plug_called = 1
endfunction
function! plug#end() abort
endfunction
VIM
  echo "let g:colors_name = 'nord'" > "$TEST_HOME/nord-vim/colors/nord.vim"
  run time_limited env -i HOME="$TEST_HOME" PATH=/usr/bin:/bin TERM=dumb \
    "$vim_bin" -N -u "$REPO/nvim/init.vim" -i NONE -n -es \
    -c "call writefile([exists('g:stub_plug_called') . '[' . &tabline . ']'], '$BATS_TEST_TMPDIR/out')" \
    -c 'qall!' </dev/null
  [ "$status" -eq 0 ]
  output="$(cat "$BATS_TEST_TMPDIR/out")"
  assert_lines '1[]'
}
