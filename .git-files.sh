# shellcheck shell=bash
# shellcheck disable=SC2034 # __git_ps1 reads the settings
# What bash and zsh share for git: the settings of __git_ps1, and where the
# installed git has the file that defines it. .bashrc and .zshrc read this file,
# so it must work in bash 3.2 and in zsh with its default options. Reading it
# runs no command.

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
    case "$OSTYPE" in
        # -ef: the same file, however PATH spells it.
        darwin*) [ ! "$git" -ef /usr/bin/git ] || xcode-select -p >/dev/null 2>&1 ;;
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
            # Apple and Alpine, Fedora, Arch, Debian, Homebrew
            set -- "$share/git-core/git-prompt.sh" \
                "$share/git-core/contrib/completion/git-prompt.sh" \
                "$share/git/git-prompt.sh" \
                "$exec_path/git-sh-prompt" \
                "$exec_path/../../etc/bash_completion.d/git-prompt.sh"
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
