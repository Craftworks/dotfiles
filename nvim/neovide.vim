" Neovide-only settings. init.vim sources this file only when Neovim
" runs inside Neovide (exists('g:neovide')); it is never read otherwise.

" The installer's Nerd Font for the icons, else Menlo: Neovide skips a font it
" cannot load. A guifont that is already set wins. Neovim's default is not
" empty, so ask whether anything has set it.
lua vim.o.guifont = (vim.api.nvim_get_option_info2("guifont", {}).was_set and vim.o.guifont or "MesloLGS Nerd Font Mono,Menlo") .. ":h18"
set linespace=3

" Mouse and selection: give mouse input to Neovim so the trackpad
" scrolls, and make a drag start Select mode, not Visual mode.
set mouse=a
set selectmode+=mouse

" Animations: disable cursor, scroll and window-position animations
" so redrawing feels like plain Vim.
let g:neovide_position_animation_length = 0
let g:neovide_cursor_animation_length = 0.0
let g:neovide_cursor_trail_size = 0
let g:neovide_cursor_animate_in_insert_mode = v:false
let g:neovide_cursor_animate_command_line = v:false
let g:neovide_scroll_animation_far_lines = 0
let g:neovide_scroll_animation_length = 0.0

if has('mac')
  " Mac keys: <D-*> is the Command key (⌘), which macOS lets apps
  " use freely, so mirror the usual Mac shortcuts.
  " ⌘T: new tab (<C-u> is Ctrl+U: clears any count typed before)
  nnoremap <D-t> :<C-u>tabnew<Return>
  " ⌘B: open or close the file explorer, as <Space>e does. Only where
  " tree.lua, sourced before this file, has defined that map.
  if !empty(maparg('<Space>e', 'n'))
    nmap <D-b> <Space>e
  endif
  " ⌘W: close window or tab, and quit Neovide on the last one, asking about
  " unsaved changes. A quit, not :close, so that tree.lua sees it.
  nnoremap <silent> <D-w> :<C-u>confirm quit<Return>
  " ⌘S: save (from insert mode, <C-o> is Ctrl+O: one normal command)
  nnoremap <D-s> :<C-u>write<Return>
  inoremap <D-s> <C-o>:<C-u>write<Return>
  vnoremap <D-s> :<C-u>write<Return>
  " ⌘C: copy the selection to the system clipboard (+ register)
  vnoremap <D-c> "+y
  " ⌘V: paste (<C-r> is Ctrl+R: insert a register, + is the clipboard)
  nnoremap <D-v> "+p
  vnoremap <D-v> "+p
  inoremap <D-v> <C-r>+
  cnoremap <D-v> <C-r>+
  " ⌘= / ⌘+ / ⌘;: zoom in, ⌘-: zoom out, ⌘0: back to 100%, in every mode.
  " ⌘; is the + key of a JIS keyboard without Shift.
  lua << EOF
  local function map(lhs, scale)
    vim.keymap.set({ "n", "v", "i", "c", "t" }, lhs, function()
      vim.g.neovide_scale_factor = scale(vim.g.neovide_scale_factor or 1.0)
    end)
  end
  for _, lhs in ipairs({ "<D-=>", "<D-+>", "<D-;>" }) do
    map(lhs, function(now) return now * 1.1 end)
  end
  map("<D-->", function(now) return now / 1.1 end)
  map("<D-0>", function() return 1.0 end)
EOF

  " Transparency (on hold): uncomment the block below to enable it;
  " ⌘] and ⌘[ then raise and lower the window opacity while running.
  " let g:neovide_opacity = 0.8
  " function! s:ChangeTransparency(delta) abort
  "   let g:neovide_opacity = g:neovide_opacity + a:delta
  "   if g:neovide_opacity > 1
  "     let g:neovide_opacity = 1
  "   elseif g:neovide_opacity < 0
  "     let g:neovide_opacity = 0
  "   endif
  " endfunction
  " nnoremap <silent> <D-]> :<C-u>call <SID>ChangeTransparency(0.01)<Return>
  " nnoremap <silent> <D-[> :<C-u>call <SID>ChangeTransparency(-0.01)<Return>
else
  " Windows / Linux keys: the Super key is mostly taken by the OS,
  " so use Ctrl keys instead, as the Neovide FAQ suggests.
  " Ctrl+T: new tab (the tag jump back on this key is lost)
  nnoremap <C-t> :<C-u>tabnew<Return>
  " Ctrl+F4: close window or tab, Windows style
  nnoremap <silent> <C-F4> :<C-u>confirm quit<Return>
  " Ctrl+S: save (from insert mode, <C-o> is Ctrl+O)
  nnoremap <C-s> :<C-u>write<Return>
  inoremap <C-s> <C-o>:<C-u>write<Return>
  vnoremap <C-s> :<C-u>write<Return>
  " Ctrl+C: copy the selection to the system clipboard (+ register)
  vnoremap <C-c> "+y
  " Ctrl+V: paste (visual block moves to Ctrl+Q; <C-r> is Ctrl+R)
  nnoremap <C-v> "+p
  vnoremap <C-v> "+p
  inoremap <C-v> <C-r>+
  cnoremap <C-v> <C-r>+
  " Ctrl+Insert: copy, Shift+Insert: paste, Shift+Delete: cut
  vnoremap <C-Insert> "+y
  nnoremap <S-Insert> "+p
  vnoremap <S-Insert> "+p
  inoremap <S-Insert> <C-r>+
  vnoremap <S-Del> "+x
  " Ctrl+Tab / Ctrl+Shift+Tab: next / previous tab (same as Ctrl+N / Ctrl+P)
  nnoremap <C-Tab> :<C-u>tabn<Return>
  nnoremap <C-S-Tab> :<C-u>tabp<Return>
endif
