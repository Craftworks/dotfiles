# Read by interactive shells. PATH belongs in .zshenv, not here.

# History. Linux zsh leaves HISTFILE unset, which would keep no history.
HISTFILE=$HOME/.zsh_history
HISTSIZE=9999
SAVEHIST=9999
setopt append_history hist_ignore_dups hist_ignore_space

# zsh switches to vi mode when EDITOR/VISUAL contains "vi"; keep emacs keys.
bindkey -e

# One color definition for GNU ls, gls and completion lists. or / mi make
# broken symlinks and their missing targets bold red.
export LS_COLORS='di=01;34:ln=01;36:or=01;31:mi=01;31:ex=01;32:so=01;35:pi=33:bd=01;33:cd=01;33'
# BSD ls: the same colors where it has a slot. It has none for broken links (#13).
export LSCOLORS='ExGxFxdxCxDxDxabagacad'

if [[ $OSTYPE == darwin* ]]; then
  if (( $+commands[gls] )); then
    alias ls='gls --color=auto'
  else
    alias ls='ls -G'
  fi
else
  alias ls='ls --color=auto'
fi
alias ll='ls -alF'
alias la='ls -A'
alias lh='ls -lFh'
alias grep='grep --color=auto'

# -i: skip completion directories owned by another user (Homebrew installed by
# an admin) instead of asking on every shell start.
autoload -Uz compinit
compinit -i
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}

# Prompt: user@host:dir (branch)%  — the % turns red after a failing command.
# PROMPT is rebuilt in precmd rather than using prompt_subst, so `$(...)` in a
# branch name is never run. A branch name may also contain `%`, which the prompt
# would read as an escape (`%{...%}` reaches the terminal), so it is doubled.
autoload -Uz vcs_info add-zsh-hook
zstyle ':vcs_info:*' enable git
zstyle ':vcs_info:git:*' formats ' (%b)'
zstyle ':vcs_info:git:*' actionformats ' (%b|%a)'
_dotfiles_prompt() {
  vcs_info
  PROMPT="%B%F{green}%n@%m%f%b:%B%F{blue}%1~%f%b%F{yellow}${vcs_info_msg_0_//\%/%%}%f%(?..%F{red})%#%f "
}
add-zsh-hook precmd _dotfiles_prompt

# Machine-specific overrides (not in the repo).
if [[ -r ${ZDOTDIR:-$HOME}/.zshrc-local ]]; then
  source "${ZDOTDIR:-$HOME}/.zshrc-local"
fi
