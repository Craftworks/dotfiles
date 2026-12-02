# Read by login shells, after ~/.zshenv and (on macOS) /etc/zprofile, whose
# path_helper moves the system directories ahead of ours. Run the full
# `brew shellenv` here, then source .zshenv again so ~/.local/bin is first.

for _dotfiles_brew in /opt/homebrew/bin/brew /usr/local/bin/brew; do
  if [[ -x $_dotfiles_brew ]]; then
    eval "$($_dotfiles_brew shellenv)"
    break
  fi
done
unset _dotfiles_brew

source "${ZDOTDIR:-$HOME}/.zshenv"
