" Run by both installers in headless Neovim after PlugInstall!, which exits 0
" even when a clone fails or a plugin could not be moved to its pin. Quits with
" 0 only when every plugin is on disk and every pinned one is at its commit;
" anything else, an error in this file included, quits with 2.
try
  let s:missing = []
  let s:off_pin = []
  for [s:name, s:plug] in items(get(g:, 'plugs', {}))
    if !isdirectory(expand(s:plug.dir))
      call add(s:missing, s:name)
    elseif has_key(s:plug, 'commit')
      let s:head = trim(system(['git', '-C', expand(s:plug.dir), 'rev-parse', 'HEAD']))
      if v:shell_error || s:head !=# s:plug.commit
        call add(s:off_pin, s:name . ' (HEAD ' . s:head . ', pinned ' . s:plug.commit . ', in ' . s:plug.dir . ')')
      endif
    endif
  endfor

  if empty(s:missing) && empty(s:off_pin)
    quitall!
  endif
  if !empty(s:missing)
    echomsg 'dotfiles install: missing plugins: ' . join(s:missing, ', ')
  endif
  if !empty(s:off_pin)
    echomsg 'dotfiles install: plugins not at their pinned commit: ' . join(s:off_pin, '; ')
    echomsg 'dotfiles install: local changes are never discarded; undo yours in that directory (or remove the directory) and re-run'
  endif
catch
  echomsg 'dotfiles install: plugin check failed: ' . v:exception . ' at ' . v:throwpoint
endtry
" Headless messages have no final newline; end the line before the installer's.
echomsg ''
cquit 2
