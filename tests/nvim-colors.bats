#!/usr/bin/env bats
# Loads nvim/colors.vim alone in a real headless Neovim, the one on the
# developer's PATH (skipped when missing), with a stub in place of each of the
# two nord schemes. Checks the highlights that result.

setup() {
  REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  NVIM_BIN="$(command -v nvim || true)"
  [ -n "$NVIM_BIN" ] || skip 'no nvim on PATH'
  TEST_HOME="$BATS_TEST_TMPDIR/home"
  STUBS="$BATS_TEST_TMPDIR/stubs"
  mkdir -p "$TEST_HOME" "$STUBS/nord-vim/colors" "$STUBS/nord.nvim/colors" "$STUBS/nord.nvim/lua"

  # Stands in for nordtheme/vim: GUI colours and 16-colour terminal values.
  cat > "$STUBS/nord-vim/colors/nord.vim" <<'STUB'
highlight clear
let g:colors_name = 'nord'
set background=dark
highlight Normal guifg=#d8dee9 guibg=#2e3440 ctermfg=NONE ctermbg=NONE
highlight TabLineSel guifg=#88c0d0 guibg=#4c566a ctermfg=6 ctermbg=8
highlight StubScheme guifg=#8fbcbb ctermfg=14
highlight! link StubLink StubScheme
highlight StubNamed guifg=Red ctermfg=9
highlight StubTermOnly ctermfg=1 ctermbg=4
highlight StubOnBg guifg=#2e3440 guibg=#88c0d0
if get(g:, 'nord_uniform_diff_background', 0)
  highlight DiffAdd guifg=#a3be8c guibg=#3b4252
else
  highlight DiffAdd guifg=#a3be8c guibg=#2e3440 gui=inverse cterm=inverse
endif
STUB

  # Stands in for gbprod/nord.nvim, which also turns 'termguicolors' on.
  cat > "$STUBS/nord.nvim/lua/nord.lua" <<'STUB'
return { setup = function(options) vim.g.stub_diff_mode = options.diff.mode end }
STUB
  cat > "$STUBS/nord.nvim/colors/nord.lua" <<'STUB'
vim.o.termguicolors = true
vim.cmd('highlight clear')
vim.g.colors_name = 'nord'
vim.g.stub_loads = (vim.g.stub_loads or 0) + 1
vim.cmd('highlight StubScheme guifg=#5e81ac')
vim.cmd('highlight Normal guifg=#d8dee9 guibg=#2e3440')
vim.cmd('highlight StubOnBg guifg=#2e3440 guibg=#88c0d0')
vim.cmd('highlight NvimTreeGitDirty guifg=#ebcb8b')
if vim.g.stub_diff_mode == 'fg' then
  vim.cmd('highlight DiffAdd guifg=#a3be8c guibg=NONE')
end
STUB
}

# run_nvim [<command before colors.vim>] — starts Neovim, sources colors.vim as
# init.vim does, then runs the script on stdin after startup, where 'OptionSet'
# fires. The script appends to `out`; the lines end up in $output.
run_nvim() {
  {
    echo 'let out = []'
    echo 'function! Hl(group, what, mode) abort'
    echo '  return synIDattr(synIDtrans(hlID(a:group)), a:what, a:mode)'
    echo 'endfunction'
    cat
    echo "call writefile(out, '$BATS_TEST_TMPDIR/out')"
    echo 'qall!'
  } > "$BATS_TEST_TMPDIR/check.vim"

  run env -i HOME="$TEST_HOME" PATH=/usr/bin:/bin \
    "$NVIM_BIN" --headless -u NONE -i NONE \
    --cmd "call timer_start(10000, {-> execute('cquit 3')})" \
    --cmd "set runtimepath^=$STUBS/nord.nvim" \
    --cmd "let g:plugs = {'nord-vim': {'dir': '$STUBS/nord-vim/'}}" \
    --cmd "${1:-}" \
    -c "source $REPO/nvim/colors.vim" \
    -c "autocmd VimEnter * ++nested source $BATS_TEST_TMPDIR/check.vim"
  [ "$status" -eq 0 ] && [ -z "$output" ] || {
    echo "nvim exit $status: $output" >&2
    return 1
  }
  output="$(cat "$BATS_TEST_TMPDIR/out")"
}

@test "without 24-bit colour: nordtheme/vim, each colour as its nearest 256-colour index" {
  run_nvim <<'VIM'
call add(out, 'termguicolors ' . &termguicolors)
call add(out, 'Normal ' . Hl('Normal', 'fg', 'cterm') . ' ' . Hl('Normal', 'bg', 'cterm'))
call add(out, 'TabLineSel ' . Hl('TabLineSel', 'fg', 'cterm') . ' ' . Hl('TabLineSel', 'bg', 'cterm'))
call add(out, 'StubScheme ' . Hl('StubScheme', 'fg', 'cterm'))
call add(out, 'StubLink ' . (synIDtrans(hlID('StubLink')) == hlID('StubScheme')))
call add(out, 'WhitespaceEOL ' . Hl('WhitespaceEOL', 'bg', 'cterm'))
VIM
  [ "$output" = "termguicolors 0
Normal 254 233
TabLineSel 110 240
StubScheme 109
StubLink 1
WhitespaceEOL 131" ]
}

@test "without 24-bit colour: none of the terminal's 16 colours is left" {
  run_nvim <<'VIM'
call add(out, 'StubNamed ' . Hl('StubNamed', 'fg', 'cterm'))
call add(out, 'StubTermOnly [' . Hl('StubTermOnly', 'fg', 'cterm') . '] [' . Hl('StubTermOnly', 'bg', 'cterm') . ']')
VIM
  # A named GUI colour is converted too; without a GUI colour there is none.
  [ "$output" = "StubNamed 196
StubTermOnly [] []" ]
}

@test "without 24-bit colour: diffs are coloured text on a dark background" {
  run_nvim <<'VIM'
call add(out, 'DiffAdd ' . Hl('DiffAdd', 'fg', 'cterm') . ' ' . Hl('DiffAdd', 'bg', 'cterm') . ' reverse=' . Hl('DiffAdd', 'reverse', 'cterm'))
VIM
  [ "$output" = 'DiffAdd 144 238 reverse=' ]
}

@test "without 24-bit colour: the file tree's git status has nord.nvim's colours" {
  run_nvim <<'VIM'
for name in ['Dirty', 'New', 'Deleted', 'Ignored']
  call add(out, name . ' ' . Hl('NvimTreeGit' . name . 'Icon', 'fg', 'cterm'))
endfor
VIM
  [ "$output" = "Dirty 186
New 144
Deleted 131
Ignored 60" ]
}

@test "nord's background is darker with and without 24-bit colour; text in it is not" {
  run_nvim <<'VIM'
call add(out, Hl('Normal', 'bg#', 'gui') . ' ' . Hl('StubOnBg', 'fg#', 'gui'))
set termguicolors
call add(out, Hl('Normal', 'bg#', 'gui') . ' ' . Hl('StubOnBg', 'fg#', 'gui'))
VIM
  [ "$output" = "#13161b #2e3440
#13161b #2e3440" ]
}

@test "the file tree is black and its status line shows nothing" {
  run_nvim <<'VIM'
for name in ['Normal', 'NormalNC', 'SignColumn']
  call add(out, name . ' ' . Hl('NvimTree' . name, 'bg', 'cterm'))
endfor
call add(out, 'StatusLine ' . Hl('NvimTreeStatusLine', 'fg', 'cterm') . ' ' . Hl('NvimTreeStatusLine', 'bg', 'cterm'))
set termguicolors
call add(out, 'Normal ' . Hl('NvimTreeNormal', 'bg#', 'gui'))
call add(out, 'StatusLineNC ' . Hl('NvimTreeStatusLineNC', 'fg#', 'gui') . ' ' . Hl('NvimTreeStatusLineNC', 'bg#', 'gui'))
VIM
  [ "$output" = "Normal 16
NormalNC 16
SignColumn 16
StatusLine 16 16
Normal #000000
StatusLineNC #000000 #000000" ]
}

@test "a highlight that a plugin defines during startup is converted too" {
  run_nvim 'autocmd VimEnter * highlight LatePlugin guifg=#bf616a ctermfg=1' <<'VIM'
call add(out, 'LatePlugin ' . Hl('LatePlugin', 'fg', 'cterm'))
VIM
  [ "$output" = 'LatePlugin 131' ]
}

@test "turning termguicolors on switches to gbprod/nord.nvim with fg diffs" {
  run_nvim <<'VIM'
set termguicolors
call add(out, 'StubScheme ' . Hl('StubScheme', 'fg#', 'gui'))
call add(out, 'DiffAdd ' . Hl('DiffAdd', 'fg#', 'gui'))
call add(out, 'WhitespaceEOL ' . Hl('WhitespaceEOL', 'bg#', 'gui'))
call add(out, 'loads ' . g:stub_loads)
call add(out, 'tree icon ' . Hl('NvimTreeGitDirtyIcon', 'fg#', 'gui'))
VIM
  [ "$output" = "StubScheme #5e81ac
DiffAdd #a3be8c
WhitespaceEOL #bf616a
loads 1
tree icon #ebcb8b" ]
}

@test "termguicolors set before the colour file is read: gbprod/nord.nvim from the start" {
  run_nvim 'set termguicolors' <<'VIM'
call add(out, 'StubScheme ' . Hl('StubScheme', 'fg#', 'gui'))
VIM
  [ "$output" = 'StubScheme #5e81ac' ]
}

@test "in Neovide: gbprod/nord.nvim from the start" {
  run_nvim 'let g:neovide = v:true' <<'VIM'
call add(out, 'termguicolors ' . &termguicolors)
call add(out, 'StubScheme ' . Hl('StubScheme', 'fg#', 'gui'))
call add(out, 'WhitespaceEOL ' . Hl('WhitespaceEOL', 'bg#', 'gui'))
VIM
  [ "$output" = "termguicolors 1
StubScheme #5e81ac
WhitespaceEOL #bf616a" ]
}
