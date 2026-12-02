# Read by every zsh, including non-interactive ones (`zsh -c`, `ssh host cmd`).
# Contract (CONTRACTS.md): PATH only; no output and no external commands, so
# it stays silent and fast. ~/.local/bin (the pinned Neovim) comes first,
# Homebrew next. .zprofile sources this again after path_helper reorders PATH.

typeset -U path PATH

# Same bin/sbin that `brew shellenv` adds; found by a file test, not by running
# brew. The full `brew shellenv` (MANPATH, HOMEBREW_*) runs in .zprofile.
for _dotfiles_brew_prefix in /opt/homebrew /usr/local; do
  if [[ -x $_dotfiles_brew_prefix/bin/brew ]]; then
    path=($_dotfiles_brew_prefix/bin $_dotfiles_brew_prefix/sbin $path)
    break
  fi
done
unset _dotfiles_brew_prefix

if [[ -d $HOME/.local/bin ]]; then
  path=($HOME/.local/bin $path)
fi

# Machine-specific overrides (not in the repo). Every zsh reads it, and login
# shells read it twice (via .zprofile), so it must follow the contract above and
# be safe to repeat.
if [[ -r ${ZDOTDIR:-$HOME}/.zshenv-local ]]; then
  source "${ZDOTDIR:-$HOME}/.zshenv-local"
fi
