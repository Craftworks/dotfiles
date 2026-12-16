# Read by interactive shells. PATH belongs in .zshenv, not here.
# 対話シェルが読むファイル。PATH の設定はここではなく .zshenv に置く。

# History file and size. HISTFILE is explicit because zsh has no
# default history file; only macOS /etc/zshrc provides one.
HISTFILE=${ZDOTDIR:-$HOME}/.zsh_history
HISTSIZE=100000
SAVEHIST=100000

# Write each command as it is entered, so an abnormal exit loses
# nothing, but do not import other shells' history. Keep only the
# newest copy of a command, squeeze extra blanks, skip commands
# starting with a space, and record each command's start time.
setopt inc_append_history hist_ignore_all_dups hist_ignore_space \
       hist_reduce_blanks extended_history

# zsh switches to vi mode when EDITOR/VISUAL contains "vi"; keep emacs keys.
bindkey -e
bindkey '^[[Z' reverse-menu-complete

# Select completion candidates from a menu; match case-insensitively.
# 補完候補を選択式にし、大文字小文字を区別しない
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'

# Up/Down arrows walk only history entries starting with the typed prefix.
# 上下矢印で、入力済みの文字列から始まる履歴だけを辿る
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
bindkey '^[[A' up-line-or-beginning-search
bindkey '^[OA' up-line-or-beginning-search
bindkey '^[[B' down-line-or-beginning-search
bindkey '^[OB' down-line-or-beginning-search

# Make word boundaries for Ctrl-W and Alt-B/F behave like bash.
# Ctrl-WやAlt-B/Fの「単語の区切り」をbash寄りにする
autoload -Uz select-word-style
select-word-style bash

# Ctrl-X Ctrl-E edits the current command line in $EDITOR.
# Ctrl-X Ctrl-Eで、今打っているコマンドをエディタで編集する
autoload -Uz edit-command-line
zle -N edit-command-line
bindkey '^X^E' edit-command-line

# Allow #-comments in interactive shells, as in bash.
# 対話シェルでも # から始まるコメントを許可する
setopt interactive_comments

# LS_COLORS (nord; truecolor/8-bit selected by COLORTERM in ~/.lscolors).
# Completion lists reuse the same definition below.
[ -r ~/.lscolors ] && . ~/.lscolors
# BSD ls fallback where GNU ls is unavailable. It has no slot for broken links.
export LSCOLORS='ExGxFxdxCxDxDxabagacad'

# Prefer GNU ls so LS_COLORS applies (gls on macOS, ls elsewhere).
# Fall back to BSD ls -G, which uses LSCOLORS, when gls is unavailable.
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
  PROMPT="%F{245}%n@%m%f:%B%F{31}%1~%f%b%F{173}${vcs_info_msg_0_//\%/%%}%f%(?..%F{red})%#%f "
}
add-zsh-hook precmd _dotfiles_prompt

# Icons in Neovim's file tree (nvim/tree.lua). macOS local has the Nerd Font;
# the LC_ prefix lets ssh carry the value to other hosts (docs/adr/0004).
# A value already set wins.
if [[ $OSTYPE == darwin* && -r $HOME/.dotfiles-profile && $(<$HOME/.dotfiles-profile) == local ]]; then
  export LC_HAS_NERD_FONT=${LC_HAS_NERD_FONT:-1}
fi

# Machine-specific overrides (not in the repo).
if [[ -r ${ZDOTDIR:-$HOME}/.zshrc-local ]]; then
  source "${ZDOTDIR:-$HOME}/.zshrc-local"
fi
