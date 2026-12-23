# for setting history length see HISTSIZE and HISTFILESIZE in bash(1)
HISTSIZE=9999
HISTFILESIZE=9999
HISTCONTROL=ignoredups:ignorespace

# append to the history file, don't overwrite it
shopt -s histappend

# check the window size after each command and, if necessary,
# update the values of LINES and COLUMNS.
shopt -s checkwinsize

if [ $(uname) == "Linux" ]; then
    . ~/.bashrc-linux
elif [ $(uname) == "Darwin" ]; then
    . ~/.bashrc-darwin
fi

# make less more friendly for non-text input files, see lesspipe(1)
[ -x /usr/bin/lesspipe ] && eval "$(SHELL=/bin/sh lesspipe)"

# You may want to put all your additions into a separate file like
# ~/.bash_aliases, instead of adding them here directly.
# See /usr/share/doc/bash-doc/examples in the bash-doc package.
if [ -f ~/.bash_aliases ]; then
    . ~/.bash_aliases
fi

# User executables (XDG Base Directory: $HOME/.local/bin)
if [ -d "${HOME}/.local/bin" ]; then
    PATH="${HOME}/.local/bin:${PATH}"
fi

if [ -f /etc/bash_completion ]; then
    . /etc/bash_completion
fi

# git
if [ -f ~/.git-prompt.sh ]; then
    source ~/.git-prompt.sh
fi

# __git_ps1 comes from ~/.git-prompt.sh, which only the local profile links.
if declare -F __git_ps1 >/dev/null; then
    PS1='\[\033[0m\]\u@\h\[\033[00m\]:\[\033[32m\]\W\[\033[00m\]\[\033[36m\]$(__git_ps1)\[\033[00m\]\$ '
else
    PS1='\[\033[0m\]\u@\h\[\033[00m\]:\[\033[32m\]\W\[\033[00m\]\$ '
fi

if [ "$TERM" = "xterm-256color" ] && [[ $- == *i* ]]; then
    echo -ne "\033]0;$(whoami)@$(hostname)\007"
fi

# Machine-specific overrides (not in the repo). Last, so that they win.
if [ -r ~/.bashrc-local ]; then
    . ~/.bashrc-local
fi
