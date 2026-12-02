# Read by interactive shells. PATH belongs in .zshenv, not here.

# History. Linux zsh leaves HISTFILE unset, which would keep no history.
HISTFILE=$HOME/.zsh_history
HISTSIZE=9999
SAVEHIST=9999
setopt append_history hist_ignore_dups hist_ignore_space

# zsh switches to vi mode when EDITOR/VISUAL contains "vi"; keep emacs keys.
bindkey -e

# -i: skip completion directories owned by another user (Homebrew installed by
# an admin) instead of asking on every shell start.
autoload -Uz compinit
compinit -i

# Machine-specific overrides (not in the repo).
if [[ -r ${ZDOTDIR:-$HOME}/.zshrc-local ]]; then
  source "${ZDOTDIR:-$HOME}/.zshrc-local"
fi
