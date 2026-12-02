# Read by interactive shells. PATH belongs in .zshenv, not here.

# Machine-specific overrides (not in the repo).
if [[ -r ${ZDOTDIR:-$HOME}/.zshrc-local ]]; then
  source "${ZDOTDIR:-$HOME}/.zshrc-local"
fi
