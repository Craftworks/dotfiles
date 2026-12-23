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

# Marks that __git_ps1 shows next to the branch: unstaged (*) and staged (+)
# changes, a stash ($), untracked files (%) and the difference from the upstream
# (< > <> =).
GIT_PS1_SHOWDIRTYSTATE=1
GIT_PS1_SHOWSTASHSTATE=1
GIT_PS1_SHOWUNTRACKEDFILES=1
GIT_PS1_SHOWUPSTREAM=auto

# _dotfiles_has_git — succeeds when there is a git that can be run. On a Mac
# without the Command Line Tools or Xcode, /usr/bin/git is a stub that opens an
# install dialog; it counts as no git, and is not run to find out.
_dotfiles_has_git() {
    local git
    # The program, whatever alias or function has its name.
    git="$(unalias git 2>/dev/null; unset -f git 2>/dev/null; command -v git)" || return 1
    case "$OSTYPE:$git" in
        darwin*:/usr/bin/git) xcode-select -p >/dev/null 2>&1 ;;
    esac
}

# _dotfiles_git_file completion|prompt — prints the path of that file of the
# installed git: its completion for bash, or the file that defines __git_ps1.
# Fails, printing nothing, when there is no git or it came without the file.
_dotfiles_git_file() {
    local exec_path share file
    _dotfiles_has_git || return 1
    exec_path="$(command git --exec-path 2>/dev/null)" && [ -n "$exec_path" ] || return 1
    share="$exec_path/../../share"
    case "$1" in
        completion)
            set -- "$share/git-core/git-completion.bash" \
                "$share/bash-completion/completions/git"
            ;;
        prompt)
            # Apple and Alpine, Fedora, Arch, Debian
            set -- "$share/git-core/git-prompt.sh" \
                "$share/git-core/contrib/completion/git-prompt.sh" \
                "$share/git/git-prompt.sh" \
                "$exec_path/git-sh-prompt"
            ;;
    esac
    for file in "$@"; do
        if [ -f "$file" ] && [ -r "$file" ]; then
            printf '%s\n' "$file"
            return 0
        fi
    done
    return 1
}

# _dotfiles_has_git_completion — succeeds when Tab completes git. A default
# completion (-D, not in bash 3.2) counts: bash-completion 2 has one that loads
# git's on the first Tab.
_dotfiles_has_git_completion() {
    complete -p git >/dev/null 2>&1 || complete -p -D >/dev/null 2>&1
}

# Load what the system's completion setup above did not. Completion first: before
# git 1.7.12 its file had __git_ps1 too. The files are read here and not in a
# function, where what they declare would be local.
if [[ $- == *i* ]]; then
    if ! _dotfiles_has_git_completion && _dotfiles_file="$(_dotfiles_git_file completion)"; then
        . "$_dotfiles_file"
    fi
    if ! declare -F __git_ps1 >/dev/null && _dotfiles_file="$(_dotfiles_git_file prompt)"; then
        . "$_dotfiles_file"
    fi
    unset _dotfiles_file
fi

# Looks for __git_ps1 at each prompt, so ~/.bashrc-local can still provide it.
PS1='\[\033[0m\]\u@\h\[\033[00m\]:\[\033[32m\]\W\[\033[00m\]\[\033[36m\]$(declare -F __git_ps1 >/dev/null && __git_ps1)\[\033[00m\]\$ '

if [ "$TERM" = "xterm-256color" ] && [[ $- == *i* ]]; then
    echo -ne "\033]0;$(whoami)@$(hostname)\007"
fi

# Machine-specific overrides (not in the repo). After all settings, so that they
# win.
if [ -r ~/.bashrc-local ]; then
    . ~/.bashrc-local
fi

# Say what is missing of git, but only to a person who logs in: programs also
# start login and interactive shells, with -c or without a terminal.
if shopt -q login_shell && [[ $- == *i* && -z ${BASH_EXECUTION_STRING+set} && -t 2 ]] &&
    _dotfiles_has_git; then
    if ! _dotfiles_has_git_completion; then
        printf '[WARN] %s\n' 'git completion is missing' \
            '  install the package that has it (often bash-completion or git), or source git-completion.bash from ~/.bashrc-local' >&2
    fi
    if ! declare -F __git_ps1 >/dev/null; then
        printf '[WARN] %s\n' 'git prompt (__git_ps1) is missing, so the prompt shows no branch' \
            '  install the package that has git-prompt.sh (often git), or source that file from ~/.bashrc-local' >&2
    fi
fi
