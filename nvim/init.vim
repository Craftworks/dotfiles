" Neovim config SSOT. ~/.config/nvim/init.vim is a symlink here (install.sh).
"
" Behavior depends on g:dotfiles_profile, read from ~/.dotfiles-profile:
"   portable — options, maps, encodings only. No plugins, no shell-out maps.
"   local / server — also vim-plug plugins and filetype shell-out maps.
" Missing or invalid file: falls back to portable and says so once.

let g:dotfiles_profile = 'portable'
let s:profile_file = expand('~/.dotfiles-profile')
if filereadable(s:profile_file)
  let s:profile_line = trim(get(readfile(s:profile_file, '', 1), 0, ''))
  if index(['portable', 'local', 'server'], s:profile_line) >= 0
    let g:dotfiles_profile = s:profile_line
  else
    echomsg 'dotfiles: ' . s:profile_file . ' has "' . s:profile_line . '" (expected portable|local|server); using portable. Re-run install.sh.'
  endif
else
  echomsg 'dotfiles: ' . s:profile_file . ' not found; using portable. Run install.sh.'
endif

" True when plugins were requested and every one of them is on disk.
let s:plugins_ready = 0
if g:dotfiles_profile !=# 'portable'
  if empty(globpath(&runtimepath, 'autoload/plug.vim'))
    echomsg 'dotfiles: vim-plug not found (autoload/plug.vim); plugins disabled. Re-run install.sh (local/server), or install vim-plug and :PlugInstall.'
  else
    call plug#begin()
    " Every plugin is pinned by commit; the comment names the release, or says
    " why the commit has none. The installers apply a changed pin with
    " PlugInstall!.

    " nord in 256 colours, Vim included. colors.vim sources it by path: it has
    " the same scheme name as nord.nvim, so it stays off 'runtimepath'. A main
    " commit: the latest release, v0.19.0, is older.
    Plug 'nordtheme/vim', { 'as': 'nord-vim', 'commit': 'f13f5dfbb784deddbc1d8195f34dfd9ec73e2295', 'on': [] }
    " A master commit: the newest tag, ver.4.2, is from 2015.
    Plug 'Shougo/neosnippet.vim', { 'commit': 'efb2a615df2e6df9364087686dacca223fcfa16a' }
    " These three have no tags.
    Plug 'Shougo/neosnippet-snippets', { 'commit': '725c989f18e9c134cddd63a7c6b15bed5c244657' }
    Plug 'hotchpotch/perldoc-vim', { 'commit': 'ef095a51f886f6fef50005c999c12f8de9bc4061' }
    Plug 'motemen/xslate-vim', { 'commit': 'e6eff89c4f41c61171e7debacad69e13ebb95b4c' }
    " A master commit of 2026-12-14: the latest release, v4.0.0, is from 2025-03.
    Plug 'dense-analysis/ale', { 'commit': 'c24fae30534c18d5e062a2ab56306c633cba09d2' }
    " Shows IME composing text in Neovide. Keep it outside exists('g:neovide'):
    " the installer's headless PlugInstall must see it. Inert elsewhere.
    " It has no tags.
    Plug 'sevenc-nanashi/neov-ime.nvim', { 'commit': 'd4e030486d446419d836b1daa954cd1fbcb6a75e' }
    " Lua plugins: Vim must not load them.
    if has('nvim')
      " nord in 24-bit colour. A main commit: v1.1.0, the latest release, lacks
      " later Neogit, diff and treesitter fixes.
      Plug 'gbprod/nord.nvim', { 'commit': '87394d4fc35c901bbe38326a78d31ab1ead826b6' }
      " File explorer. nvim-tree-v1.20.0
      Plug 'nvim-tree/nvim-tree.lua', { 'commit': 'd0b8d652d3a776a29b09f9c14f87717e455c52f6' }
      " v0.100
      Plug 'nvim-tree/nvim-web-devicons', { 'commit': '5b9067899ee6a2538891573500e8fd6ff008440f' }
      " Marks on unstaged changes, diff in place. v0.19.0
      Plug 'nvim-mini/mini.diff', { 'commit': '92385df93f81a0934e50c03615865041bc074b28' }
      " Git status in a tab. A master commit after v3.0.0: that release, the
      " latest, still needs plenary.nvim; master does not.
      Plug 'NeogitOrg/neogit', { 'commit': 'd2e984a303db33cf8575201b6a96e29bf757bbcf' }
    endif
    call plug#end()

    let s:plugins_missing = filter(keys(g:plugs), '!isdirectory(g:plugs[v:val].dir)')
    if empty(s:plugins_missing)
      let s:plugins_ready = 1
    else
      echomsg 'dotfiles: ' . len(s:plugins_missing) . ' plugin(s) not installed (' . join(s:plugins_missing, ', ') . '); re-run install.sh or :PlugInstall.'
    endif
  endif
endif

filetype plugin indent on
syntax on

augroup filetypedetect
  autocmd BufRead,BufNewFile *.sql  set filetype=mysql
  autocmd BufRead,BufNewFile *.t    set filetype=perl
  autocmd BufRead,BufNewFile *.psgi set filetype=perl
  autocmd BufRead,BufNewFile *.tx   set filetype=xslate
augroup END

set modeline
set modelines=2
set tabstop=2
set softtabstop=2
set shiftwidth=2
set expandtab
set autoindent
set ignorecase
set smartcase
set showcmd
set nobackup
set directory-=.
set backspace=indent,eol,start
set listchars=tab:>-
" Leave the mouse to the terminal so drag-select and Cmd+C work.
set mouse=

" Inside tmux, record this Neovim's server in a pane option, so that a
" double-click on a path in another pane opens it here (~/.tmux.conf).
if has('nvim') && g:dotfiles_profile !=# 'portable' && !empty($TMUX_PANE) && executable('tmux')
  call jobstart(['tmux', 'set-option', '-p', '-t', $TMUX_PANE, '@nvim_server', v:servername])
endif


set laststatus=2
set statusline=%<%f\ %m%r%h%w%{'['.(&fenc!=''?&fenc:&enc).']['.&ff.']'}%=%l,%c%V%8P


set encoding=utf-8
set fileencoding=utf-8
set fileencodings=utf-8,cp932,sjis,euc-jp

" 改行コード
if has('win64')
  " Windowsのときは<CR+LF>を最優先する
  set fileformats=dos,unix,mac
else
  " それ以外のときは<CR>を最優先する
  set fileformats=unix,dos,mac
endif

inoremap <C-k> <ESC>
nnoremap <PageUp> :<C-u>tabp<Return>
nnoremap <PageDown> :<C-u>tabn<Return>
nnoremap <C-p> :<C-u>tabp<Return>
nnoremap <C-n> :<C-u>tabn<Return>
nnoremap <Space>w <C-w>w

nnoremap <C-k><C-k> :<C-u>set nohlsearch<Return>
nnoremap / :<C-u>set hlsearch<Return>/
nnoremap ? :<C-u>set hlsearch<Return>?
nnoremap * :<C-u>set hlsearch<Return>*
nnoremap # :<C-u>set hlsearch<Return>#

inoremap <silent> <C-D><C-D> <C-R>=strftime("%Y-%m-%d %H:%M:%S")<CR>

autocmd FileType perl setlocal dictionary=$VIMRUNTIME/syntax/perl.vim
autocmd FileType perl setlocal complete+=k
autocmd FileType perl setlocal iskeyword+=:

autocmd FileType perl setlocal et
autocmd FileType javascript setlocal ts=2 sts=2 sw=2
autocmd FileType html   setlocal ts=2 sts=2 sw=2
autocmd FileType css    setlocal ts=2 sts=2 sw=2
autocmd FileType xslate setlocal ts=2 sts=2 sw=2
autocmd FileType xslate inoremap <buffer> << </<C-p>>

" Shell-out maps assume the tools exist and a Unix shell; keep them off
" borrowed (portable) machines.
if g:dotfiles_profile !=# 'portable' && has('unix')
  " Never run commands from plain arrows: with mouse= the terminal may send
  " them on scroll. prove is for test files (*.t) only.
  autocmd FileType perl if expand('%:e') ==# 't' | exe 'nnoremap <buffer> <S-Left> :<C-u>!prove -v -I./lib -I./t/lib -I./extlib/lib/perl5 %<Return>' | endif
  autocmd FileType perl nnoremap <buffer> <S-Right> :<C-u>!perl -I./lib -I./t/lib -I./extlib/lib/perl5 %<Return>
endif

" Colours are in colors.vim, next to the real init.vim. Without the plugins,
" trailing whitespace is in the terminal's red.
if s:plugins_ready
  execute 'source' fnameescape(fnamemodify(resolve(expand('<sfile>:p')), ':h') . '/colors.vim')
else
  highlight WhitespaceEOL ctermbg=red guibg=red
endif
match WhitespaceEOL /\s\+$/

augroup vimrc-auto-mkdir  " {{{
  autocmd!
  autocmd BufWritePre * call s:auto_mkdir(expand('<afile>:p:h'))
  function! s:auto_mkdir(dir)  " {{{
    if !isdirectory(a:dir)
      call mkdir(a:dir, 'p')
    endif
  endfunction  " }}}
augroup END  " }}}


" The file explorer's settings are in tree.lua, mini.diff's and Neogit's in
" git.lua, both next to the real init.vim.
if s:plugins_ready && has('nvim')
  execute 'source' fnameescape(fnamemodify(resolve(expand('<sfile>:p')), ':h') . '/tree.lua')
  execute 'source' fnameescape(fnamemodify(resolve(expand('<sfile>:p')), ':h') . '/git.lua')
endif

if s:plugins_ready
  " ALE lints on save only and skips linters that are not installed.
  " Never lint on open: `perl -c` runs the file's BEGIN and use blocks.
  let g:ale_lint_on_enter = 0
  let g:ale_lint_on_filetype_changed = 0
  let g:ale_lint_on_insert_leave = 0
  let g:ale_lint_on_text_changed = 'never'
  if has('unix')
    " ALE leaves its perl linter off unless it is listed.
    let g:ale_linters = {'perl': ['perl', 'perlcritic']}
    let g:ale_perl_perl_options = '-c -Mwarnings -I./lib -I./t/lib -I./extlib/lib/perl5'
  endif

  " ALE runs cfn-lint on yaml.cloudformation. Detect templates by top-level
  " key, as the CloudFormation Language Server does (case-sensitive).
  " BufWritePre covers new files before ALE lints them.
  function! s:detect_cloudformation() abort
    if &filetype !=# 'yaml.cloudformation'
          \ && match(getline(1, '$'), '\C^\(AWSTemplateFormatVersion\|Resources\|Transform\)\s*:') >= 0
      set filetype=yaml.cloudformation
    endif
  endfunction
  augroup dotfiles-cloudformation
    autocmd!
    if executable('cfn-lint')
      autocmd BufRead,BufWritePre *.yaml,*.yml,*.template,*.cfn nested call s:detect_cloudformation()
    endif
  augroup END

  autocmd FileType perl nnoremap <buffer> K :Perldoc<Return>

  " neosnippet
  "
  " Plugin key-mappings.
  " Note: It must be "imap" and "smap".  It uses <Plug> mappings.
  imap <C-s> <Plug>(neosnippet_expand_or_jump)
  smap <C-s> <Plug>(neosnippet_expand_or_jump)
  xmap <C-s> <Plug>(neosnippet_expand_target)
  " SuperTab like snippets behavior.
  " Note: It must be "imap" and "smap".  It uses <Plug> mappings.
  imap <expr><TAB>
   \ pumvisible() ? "\<C-n>" :
   \ neosnippet#expandable_or_jumpable() ?
   \    "\<Plug>(neosnippet_expand_or_jump)" : "\<TAB>"
  smap <expr><TAB> neosnippet#expandable_or_jumpable() ?
   \ "\<Plug>(neosnippet_expand_or_jump)" : "\<TAB>"
  " For conceal markers.
  if has('conceal')
    set conceallevel=2 concealcursor=niv
  endif
  " Personal snippets are machine-local (not tracked in this repo).
  let g:neosnippet#snippets_directory =
        \ (has('nvim') ? stdpath('config') : expand('~/.vim')) . '/snippets'
endif

" Neovide-only settings live in neovide.vim, next to the real init.vim.
if exists('g:neovide')
  execute 'source' fnameescape(fnamemodify(resolve(expand('<sfile>:p')), ':h') . '/neovide.vim')
endif
