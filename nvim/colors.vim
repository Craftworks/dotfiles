" nord, in 24-bit and 256 colours. init.vim sources this, only when the plugins
" are ready. Plain Vim reads it too: only what is under has('nvim') may use Lua.
"
" gbprod/nord.nvim (24-bit and Neovide) and nordtheme/vim (the rest) are both
" named nord, so the first on 'runtimepath' wins. nordtheme/vim is kept off it
" (vim-plug 'on': []) and sourced by its path.
"
" Sourcing it needs g:plugs from vim-plug, with 'nord-vim' on disk. It loads the
" scheme, fixes 'background' to dark, darkens nord's background, and keeps
" WhitespaceEOL, the file tree's black sidebar and its git status coloured.
" The caller matches WhitespaceEOL.

let s:truecolor = v:false
let s:levels = [0, 95, 135, 175, 215, 255]
let s:cache = {}
" nord's background, and the darker one shown in its place.
let s:nord_bg = '#2e3440'
let s:dark_bg = '#13161b'

function! s:nearest_level(value) abort
  let best = 0
  for i in range(1, 5)
    if abs(s:levels[i] - a:value) < abs(s:levels[best] - a:value)
      let best = i
    endif
  endfor
  return best
endfunction

function! s:distance(a, b) abort
  return (a:a[0] - a:b[0]) * (a:a[0] - a:b[0])
        \ + (a:a[1] - a:b[1]) * (a:a[1] - a:b[1])
        \ + (a:a[2] - a:b[2]) * (a:a[2] - a:b[2])
endfunction

" The index from 16 to 255 nearest to '#rrggbb' by squared RGB distance:
" the nearest of the colour cube and of the grey ramp.
function! s:to256(hex) abort
  let key = tolower(a:hex)
  if !has_key(s:cache, key)
    let rgb = map([1, 3, 5], {_, i -> str2nr(strpart(key, i, 2), 16)})
    let cube = map(copy(rgb), {_, v -> s:nearest_level(v)})
    let grey = min([23, max([0, ((rgb[0] + rgb[1] + rgb[2]) / 3 - 3) / 10])])
    if s:distance(rgb, repeat([8 + 10 * grey], 3))
          \ < s:distance(rgb, map(copy(cube), {_, i -> s:levels[i]}))
      let s:cache[key] = 232 + grey
    else
      let s:cache[key] = 16 + 36 * cube[0] + 6 * cube[1] + cube[2]
    endif
  endif
  return s:cache[key]
endfunction

" A highlight's GUI colour as '#rrggbb', or '' when it has none. Neovim's and
" Vim's own highlights give some colours by name.
function! s:gui_colour(id, attr) abort
  let colour = synIDattr(a:id, a:attr, 'gui')
  if colour ==# '' || colour[0] ==# '#'
    return colour
  endif
  if has('nvim')
    let value = nvim_get_color_by_name(colour)
    return value < 0 ? '' : printf('#%06x', value)
  endif
  return get(get(v:, 'colornames', {}), tolower(colour), '')
endfunction

" Paint s:dark_bg wherever a highlight paints nord's background. Text in
" nord's background colour keeps it.
function! s:darken() abort
  for name in getcompletion('', 'highlight')
    let id = hlID(name)
    if synIDtrans(id) == id && tolower(s:gui_colour(id, 'bg#')) ==# s:nord_bg
      execute 'highlight' name 'guibg=' . s:dark_bg
    endif
  endfor
endfunction

" nordtheme/vim names only the terminal's 16 colours, and other highlights keep
" theirs. Give each the 256-colour counterpart of its GUI colour, or none when
" it has no GUI colour, so that the terminal's palette does not decide the look.
function! s:convert() abort
  if !has('nvim')
    " Fills v:colornames.
    runtime colors/lists/default.vim
  endif
  for name in getcompletion('', 'highlight')
    let id = hlID(name)
    if synIDtrans(id) != id
      continue
    endif
    for [what, key] in [['fg', 'ctermfg'], ['bg', 'ctermbg']]
      let colour = s:gui_colour(id, what . '#')
      if colour =~# '^#\x\{6}$'
        execute 'highlight' name key . '=' . s:to256(colour)
      elseif colour ==# '' && synIDattr(id, what, 'cterm') =~# '^\(\d\|1[0-5]\)$'
        execute 'highlight' name key . '=NONE'
      endif
    endfor
  endfor
endfunction

" The file tree is black. Its status line stays, as each window has one, but
" shows nothing: its text is black too.
function! s:tree_black() abort
  highlight NvimTreeNormal guifg=#d8dee9 guibg=#000000
  highlight! link NvimTreeNormalNC NvimTreeNormal
  highlight! link NvimTreeSignColumn NvimTreeNormal
  for name in ['EndOfBuffer', 'StatusLine', 'StatusLineNC']
    execute 'highlight! NvimTree' . name 'guifg=#000000 guibg=#000000'
  endfor
endfunction

" nord.nvim colours nvim-tree's git status through these groups, which
" nordtheme/vim lacks. nvim-tree draws with the *Icon groups and does not take
" the others up after the switch to nord.nvim, so link them here.
function! s:tree_git() abort
  for [name, colour] in [['Dirty', '#ebcb8b'], ['New', '#a3be8c'],
        \ ['Deleted', '#bf616a'], ['Ignored', '#616e88']]
    if !s:truecolor
      execute 'highlight NvimTreeGit' . name 'guifg=' . colour
    endif
    execute 'highlight! link NvimTreeGit' . name . 'Icon NvimTreeGit' . name
  endfor
endfunction

function! s:load(truecolor) abort
  " Set first: nord.nvim sets 'termguicolors', which fires OptionSet again.
  let s:truecolor = a:truecolor
  if a:truecolor
    lua require('nord').setup({ diff = { mode = 'fg' } })
    colorscheme nord
    call s:darken()
  else
    " Coloured text on a dark background, not its default inverse blocks.
    let g:nord_uniform_diff_background = 1
    execute 'source' fnameescape(g:plugs['nord-vim'].dir . 'colors/nord.vim')
    " Sourcing a file fires no ColorScheme: plugins redo their highlights on it.
    doautocmd <nomodeline> ColorScheme nord
    call s:darken()
    call s:convert()
  endif
endfunction

augroup dotfiles-colors
  autocmd!
  autocmd ColorScheme * highlight WhitespaceEOL ctermbg=131 guibg=#bf616a
  autocmd ColorScheme nord call s:tree_black() | call s:tree_git()
  " Plugins set up after this file define highlights of their own.
  autocmd VimEnter * call s:darken() | if !s:truecolor | call s:convert() | endif
  if has('nvim')
    " Neovim turns 'termguicolors' on after startup, when it finds that the
    " terminal has 24-bit colour. Never set it here: Neovim then leaves it.
    autocmd OptionSet termguicolors nested
          \ if &termguicolors && !s:truecolor | call s:load(v:true) | endif
  endif
augroup END

" nord is dark only. Set before loading: a later change of 'background', by
" Neovim asking the terminal too, would reload 'nord', which is nord.nvim.
set background=dark
call s:load(has('nvim') && (exists('g:neovide') || &termguicolors))
