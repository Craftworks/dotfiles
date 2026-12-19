#!/usr/bin/env bash
# PROTOTYPE, throwaway (issue #79): what should the tmux status line, colours
# and pane borders look like?
#
# Plan: three structurally different looks (A, B, C) x three palettes, switched
# live in one tmux session that has the side-pane layout from #74.
#
#   bash run.sh          start (or reattach to) the prototype session
#   bash run.sh clean    end it and delete ~/.cache/tmux-prototype-79
#
# Keys (prefix is Ctrl-t, as decided in #70):
#   Ctrl-t V   next look        A: bottom bar, minimal
#                               B: top bar, a title on every pane border
#                               C: bottom bar in blocks, inactive panes dimmed
#   Ctrl-t P   next palette     nord (as .lscolors) / prompt (zsh prompt's
#                               256 colours) / ansi (iTerm2's own palette)
#   Ctrl-t B   ring the bell in window 1 a second later (switch away first
#              to see the bell flag; the look of that flag is part of the
#              question, #72)
#
# Nothing is installed. tmux runs on a server of its own (-L proto79) with a
# temporary config, so ~/.tmux.conf and other sessions are not touched. It
# can be run plainly in iTerm2, inside a tmux -CC tab (as the inner tmux of the
# real setup), or copied to a server.
set -euo pipefail

base="$HOME/.cache/tmux-prototype-79"
sock=proto79

die() { echo "prototype: $*" >&2; exit 1; }
t() { tmux -u -L "$sock" -f "$base/tmux.conf" "$@"; }

command -v tmux >/dev/null || die "tmux is not installed (macOS: brew install tmux)"

if [[ ${1:-} == clean ]]; then
  tmux -L "$sock" kill-server 2>/dev/null || true
  rm -rf "$base"
  echo "prototype: cleaned up"
  exit
fi
[[ $# -eq 0 ]] || die "usage: bash run.sh [clean]"
[[ -z ${TMUX:-} ]] || die "run this outside tmux (an iTerm2 tmux -CC tab is fine)"

if t has-session -t demo 2>/dev/null; then
  exec tmux -u -L "$sock" attach -t demo
fi

mkdir -p "$base/practice/src"

# --- practice files for the panes ------------------------------------------
cat > "$base/practice/src/app.py" <<'PY'
def parse(line):
    key, _, value = line.partition("=")
    return key.strip(), value.strip()


def load(path):
    with open(path) as f:
        return dict(parse(l) for l in f if "=" in l)


def main():
    print(load("app.conf"))


if __name__ == "__main__":
    main()
PY

# A stand-in for an agent TUI: sets its pane title, as Claude Code does, and
# prints some coloured output. No agent is run.
cat > "$base/fake-agent.sh" <<'EOF'
#!/usr/bin/env bash
title=${1:-Fixing parse() in src/app.py}
printf '\033]2;%s\033\\' "$title"
clear
printf '\033[1;38;5;173m●\033[0m %s\n\n' "$title"
printf '  \033[2mRead\033[0m src/app.py\n'
printf '  \033[2mEdit\033[0m src/app.py:2\n'
printf '  \033[32m+    if line.lstrip().startswith("#"):\033[0m\n'
printf '  \033[32m+        return None\033[0m\n'
printf '  \033[31m-    key, _, value = line.partition("=")\033[0m\n\n'
printf '  Done. Comment lines are now skipped.\n\n'
printf '\033[38;5;245m╭──────────────────────────────╮\033[0m\n'
printf '\033[38;5;245m│\033[0m > \033[7m \033[0m                          \033[38;5;245m│\033[0m\n'
printf '\033[38;5;245m╰──────────────────────────────╯\033[0m\n'
exec sleep 1000000
EOF
chmod +x "$base/fake-agent.sh"

# --- looks and palettes ----------------------------------------------------
# apply.sh writes a config for the current look and palette and sources it.
# Every look sets every option it touches, so switching never leaves options
# behind from the previous look.
cat > "$base/apply.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
base="$(cd "$(dirname "$0")" && pwd)"
sock=$1 what=${2:-}
looks=(A B C) palettes=(nord prompt ansi)
look=$(cat "$base/look" 2>/dev/null || echo A)
pal=$(cat "$base/palette" 2>/dev/null || echo nord)
next() { local cur=$1; shift; local a=("$@") i; for i in "${!a[@]}"; do [[ ${a[$i]} == "$cur" ]] && { echo "${a[$(( (i + 1) % ${#a[@]} ))]}"; return; }; done; echo "${a[0]}"; }
case $what in
  look) look=$(next "$look" "${looks[@]}") ;;
  palette) pal=$(next "$pal" "${palettes[@]}") ;;
esac
echo "$look" > "$base/look"; echo "$pal" > "$base/palette"

case $pal in
  nord)   bar=#3b4252 fg=#d8dee9 dim=#7b88a1 acc=#88c0d0 accfg=#2e3440 bell=#ebcb8b bellfg=#2e3440 border=#434c5e active=#88c0d0 shade=#262a33 ;;
  prompt) bar=colour236 fg=colour250 dim=colour245 acc=colour31 accfg=colour255 bell=colour173 bellfg=colour16 border=colour238 active=colour31 shade=colour234 ;;
  ansi)   bar=default fg=default dim=brightblack acc=blue accfg=black bell=yellow bellfg=black border=brightblack active=blue shade=default ;;
esac

case $look in
  A) name='bottom bar, minimal' ;;
  B) name='top bar, pane titles on borders' ;;
  C) name='bottom blocks, inactive panes dimmed' ;;
esac

conf=$base/current.conf
{
  echo "set -g status on"
  echo "set -g status-left-length 40"
  echo "set -g status-right-length 60"
  echo "set -g message-style 'bg=$acc,fg=$accfg'"
  echo "set -g mode-style 'bg=$acc,fg=$accfg'"
  echo "set -g pane-border-lines single"
  echo "set -g window-status-separator ''"
  # The bell flag stands out the same way in every look; only its shape differs.
  echo "set -g window-status-bell-style 'bg=$bell,fg=$bellfg,bold'"
  case $look in
    A)
      echo "set -g status-position bottom"
      echo "set -g status-justify left"
      echo "set -g status-style 'bg=$bar,fg=$fg'"
      echo "set -g status-left '#[fg=$acc,bold] #S #[default]'"
      echo "set -g status-right '#[fg=$dim]#(whoami)@#h '"
      echo "set -g window-status-format ' #I:#W#{?window_bell_flag, !,} '"
      echo "set -g window-status-current-format '#[fg=$acc,bold] #I:#W '"
      echo "set -g window-status-style 'fg=$dim'"
      echo "set -g window-status-current-style 'default'"
      echo "set -g pane-border-status off"
      echo "set -g pane-border-style 'fg=$border'"
      echo "set -g pane-active-border-style 'fg=$active'"
      echo "set -g window-style 'default'"
      echo "set -g window-active-style 'default'"
      ;;
    B)
      echo "set -g status-position top"
      echo "set -g status-justify left"
      echo "set -g status-style 'bg=default,fg=$dim'"
      echo "set -g status-left '#[fg=$acc,bold]#S #[default]'"
      echo "set -g status-right ''"
      echo "set -g window-status-format ' #W#{?window_bell_flag, !,} '"
      echo "set -g window-status-current-format '#[fg=$fg,bold,underscore] #W #[default]'"
      echo "set -g window-status-style 'fg=$dim'"
      echo "set -g window-status-current-style 'default'"
      echo "set -g pane-border-status top"
      echo "set -g pane-border-format '#{?pane_active,#[fg=$acc bold],#[fg=$dim]} #{pane_current_command}#{?#{!=:#{pane_title},#{host}},: #{pane_title},} '"
      echo "set -g pane-border-style 'fg=$border'"
      echo "set -g pane-active-border-style 'fg=$active'"
      echo "set -g window-style 'default'"
      echo "set -g window-active-style 'default'"
      ;;
    C)
      echo "set -g status-position bottom"
      echo "set -g status-justify centre"
      echo "set -g status-style 'bg=$bar,fg=$fg'"
      echo "set -g status-left '#[bg=$acc,fg=$accfg,bold] #S #[default]'"
      echo "set -g status-right '#[fg=$dim]#h #[bg=$acc,fg=$accfg] %H:%M '"
      echo "set -g window-status-format ' #I #W#{?window_bell_flag, !,} '"
      echo "set -g window-status-current-format '#[bg=$fg,fg=$bar,bold] #I #W '"
      echo "set -g window-status-style 'fg=$dim'"
      echo "set -g window-status-current-style 'default'"
      echo "set -g pane-border-status off"
      echo "set -g pane-border-style 'fg=$shade,bg=$shade'"
      echo "set -g pane-active-border-style 'fg=$shade,bg=$shade'"
      echo "set -g window-style 'bg=$shade'"
      echo "set -g window-active-style 'bg=default'"
      ;;
  esac
} > "$conf"

tmux -L "$sock" source-file "$conf" \; \
  display-message -d 3000 "PROTOTYPE look $look ($name) / palette $pal   [Ctrl-t V look, Ctrl-t P palette, Ctrl-t B bell]"
EOF
chmod +x "$base/apply.sh"

# --- base config (the decisions so far; not part of the question) ----------
cat > "$base/tmux.conf" <<EOF
set -g prefix C-t
unbind C-b
bind t send-prefix
bind C-t last-pane
bind h select-pane -L
bind j select-pane -D
bind k select-pane -U
bind l select-pane -R
set -g mouse on
set -s extended-keys on
set -g focus-events on
set -g history-limit 10000
set -g display-time 3000
bind V run-shell "bash '$base/apply.sh' $sock look"
bind P run-shell "bash '$base/apply.sh' $sock palette"
bind B run-shell -b "sleep 1; printf '\\\\a' > \"\\\$(tmux -L $sock display -p -t demo:1.0 '##{pane_tty}')\""
EOF

# --- the session: side-pane layout (#74), plus two more agent windows ------
editor="less"
command -v nvim >/dev/null && editor="nvim"
cd "$base/practice"
t new-session -d -s demo -n main -x 200 -y 50
t send-keys -t demo:0 "$editor src/app.py" Enter
t split-window -h -l 30% -t demo:0 "'$base/fake-agent.sh'"
t split-window -v -l 25% -t demo:0.0
t select-pane -t demo:0.0
t new-window -d -t demo:1 -n agent-2 "'$base/fake-agent.sh' 'Reviewing the retry helper'"
t new-window -d -t demo:2 -n agent-3 "'$base/fake-agent.sh' 'Waiting for input'"
bash "$base/apply.sh" "$sock" >/dev/null
[[ -z ${PROTO_NO_ATTACH:-} ]] || exit 0
exec tmux -u -L "$sock" attach -t demo
