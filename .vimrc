filetype off

" initialize plugins
call plug#begin()
Plug 'Shougo/neosnippet.vim'
Plug 'Shougo/neosnippet-snippets'
Plug 'hotchpotch/perldoc-vim'
Plug 'motemen/xslate-vim'

Plug 'prabirshrestha/vim-lsp'
Plug 'mattn/vim-lsp-settings'

Plug 'vim-denops/denops.vim'
Plug 'vim-denops/denops-helloworld.vim'

Plug 'Shougo/ddc.vim'
" ポップアップウィンドウを表示するプラグイン
Plug 'Shougo/pum.vim'
" カーソル周辺の既出単語を補完するsource
Plug 'Shougo/ddc-around'
" ファイル名を補完するsource
Plug 'LumaKernel/ddc-file'
" 入力中の単語を補完の対象にするfilter
Plug 'Shougo/ddc-matcher_head'
" 補完候補を適切にソートするfilter
Plug 'Shougo/ddc-sorter_rank'
" 補完候補の重複を防ぐためのfilter
Plug 'Shougo/ddc-converter_remove_overlap'

Plug 'w0rp/ale'

call plug#end()

filetype plugin indent on
syntax on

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

nnoremap <C-k><C-k> :<C-u>set nohlsearch<Return>
nnoremap / :<C-u>set hlsearch<Return>/
nnoremap ? :<C-u>set hlsearch<Return>?
nnoremap * :<C-u>set hlsearch<Return>*
nnoremap # :<C-u>set hlsearch<Return>#

inoremap <silent> <C-D><C-D> <C-R>=strftime("%Y-%m-%d %H:%M:%S")<CR>

autocmd FileType dockerfile nnoremap <buffer> <Up> :<C-u>!hadolint %<Return>

autocmd FileType perl setlocal dictionary=$VIMRUNTIME/syntax/perl.vim
autocmd FileType perl setlocal complete+=k
autocmd FileType perl setlocal iskeyword+=:
autocmd FileType perl nnoremap <buffer> K :Perldoc<Return>
autocmd FileType perl nnoremap <buffer> <Up> :<C-u>!perl -I./lib -I./t/lib -I./extlib/lib/perl5 -I./extlib/lib/perl5/x86_64-linux-gnu-thread-multi -wc %<Return>
autocmd FileType perl nnoremap <buffer> <Down> :<C-u>!perl -I./lib -I./t/lib -I./extlib/lib/perl5 -I./extlib/lib/perl5/x86_64-linux-gnu-thread-multi %<Return>
autocmd FileType perl nnoremap <buffer> <Left> :<C-u>!prove -v -I./lib -I./t/lib -I./extlib/lib/perl5 -I./extlib/lib/perl5/x86_64-linux-gnu-thread-multi %<Return>

autocmd FileType perl setlocal et
autocmd FileType javascript setlocal ts=2 sts=2 sw=2
autocmd FileType html   setlocal ts=2 sts=2 sw=2
autocmd FileType css    setlocal ts=2 sts=2 sw=2
autocmd FileType xslate setlocal ts=2 sts=2 sw=2
autocmd FileType xslate inoremap <buffer> << </<C-p>>
autocmd FileType cloudformation.yaml nnoremap <buffer> <Up> :<C-u>!cfn-lint %<Return>

highlight WhitespaceEOL ctermbg=red guibg=red
match WhitespaceEOL /\s\+$/

augroup vimrc-auto-mkdir  " {{{
  autocmd!
  autocmd BufWritePre * call s:auto_mkdir(expand('<afile>:p:h'))
  function! s:auto_mkdir(dir)  " {{{
    if !isdirectory(a:dir)
      call mkdir(iconv(a:dir, &encoding, &termencoding), 'p')
    endif
  endfunction  " }}}
augroup END  " }}}


augroup set-tab-highlight
  autocmd!
  autocmd ColorScheme,GUIEnter * highlight SpecialKey guibg=NONE guifg=Red
augroup END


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
let g:neosnippet#snippets_directory='~/.vim/snippets/'


" Customize global settings
" Use around source.
" https://github.com/Shougo/ddc-around
call ddc#custom#patch_global('sources', ['around'])

" Use matcher_head and sorter_rank.
" https://github.com/Shougo/ddc-matcher_head
" https://github.com/Shougo/ddc-sorter_rank
call ddc#custom#patch_global('sourceOptions', {
      \ '_': {
      \   'matchers': ['matcher_head'],
      \   'sorters': ['sorter_rank']},
      \ })

" Change source options
call ddc#custom#patch_global('sourceOptions', {
      \ 'around': {'mark': 'A'},
      \ })
call ddc#custom#patch_global('sourceParams', {
      \ 'around': {'maxSize': 500},
      \ })

" Customize settings on a filetype
call ddc#custom#patch_filetype(['c', 'cpp'], 'sources', ['around', 'clangd'])
call ddc#custom#patch_filetype(['c', 'cpp'], 'sourceOptions', {
      \ 'clangd': {'mark': 'C'},
      \ })
call ddc#custom#patch_filetype('markdown', 'sourceParams', {
      \ 'around': {'maxSize': 100},
      \ })

call ddc#custom#patch_global('completionMenu', 'pum.vim')

" Mappings

" <TAB>: completion.
inoremap <silent><expr> <TAB>
  \ ddc#map#pum_visible() ? '<C-n>' :
  \ (col('.') <= 1 <Bar><Bar> getline('.')[col('.') - 2] =~# '\s') ?
  \ '<TAB>' : ddc#map#manual_complete()

" <S-TAB>: completion back.
inoremap <expr><S-TAB>  ddc#map#pum_visible() ? '<C-p>' : '<C-h>'
inoremap <S-Tab> <Cmd>call pum#map#insert_relative(-1)<CR>
inoremap <C-n>   <Cmd>call pum#map#select_relative(+1)<CR>
inoremap <C-p>   <Cmd>call pum#map#select_relative(-1)<CR>
"inoremap <C-y>   <Cmd>call pum#map#confirm()<CR>
"noremap <C-e>   <Cmd>call pum#map#cancel()<CR>


" Use ddc.
call ddc#enable()
