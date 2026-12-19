#!/usr/bin/env bash
# PROTOTYPE, throwaway (issue #79), round 2: the status line in nord.
#
# Settled in round 1: bar at the bottom, nord colours, the active pane shown by
# its border colour. Left to choose here, by seeing it:
#   - how the session name stands out from the window list
#   - how a window with a bell is marked
#   - whether pane borders carry a title
#
#   bash run.sh          start a fresh prototype session (ends a previous one)
#   bash run.sh clean    end it and delete ~/.cache/tmux-prototype-79
#
# Keys (prefix is Ctrl-t, as decided in #70; capital letters need Shift):
#   Ctrl-t N   next session-name style   (1 frost block, 2 blue block, 3 purple text)
#   Ctrl-t A   next bell style           (1 purple, 2 soft red, 3 orange);
#              rings the bell in window agent-2 so the mark shows
#   Ctrl-t T   pane-border titles on/off
#   Ctrl-t B   ring the bell in agent-2 again (after visiting it)
# The current choice is shown for 3 seconds after each switch.
#
# Nothing is installed. tmux runs on a server of its own (-L proto79) with a
# temporary config, so ~/.tmux.conf and other sessions are not touched.
set -euo pipefail

base="$HOME/.cache/tmux-prototype-79"
sock=proto79

die() { echo "prototype: $*" >&2; exit 1; }
t() { tmux -u -L "$sock" -f "$base/tmux.conf" "$@"; }

command -v tmux >/dev/null || die "tmux is not installed (macOS: brew install tmux)"

tmux -L "$sock" kill-server 2>/dev/null || true
rm -rf "$base"
if [[ ${1:-} == clean ]]; then
  echo "prototype: cleaned up"
  exit
fi
[[ $# -eq 0 ]] || die "usage: bash run.sh [clean]"
[[ -z ${TMUX:-} ]] || die "run this outside tmux (an iTerm2 tmux -CC tab is fine)"

mkdir -p "$base/practice/src"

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
printf '  Done. Comment lines are now skipped.\n'
exec sleep 1000000
EOF
chmod +x "$base/fake-agent.sh"

# apply.sh rewrites the status options for the current choices and sources
# them. Every option it touches is set on every run.
cat > "$base/apply.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
base="$(cd "$(dirname "$0")" && pwd)"
sock=$1 what=${2:-}
st() { cat "$base/$1" 2>/dev/null || echo "$2"; }
session=$(st session 1) bell=$(st bell 1) titles=$(st titles off)
case $what in
  session) session=$(( session % 3 + 1 )) ;;
  bell) bell=$(( bell % 3 + 1 )) ;;
  titles) [[ $titles == on ]] && titles=off || titles=on ;;
esac
echo "$session" > "$base/session"; echo "$bell" > "$base/bell"; echo "$titles" > "$base/titles"

# nord: polar night #2e3440 #3b4252 #434c5e #4c566a, snow #d8dee9 #eceff4,
# frost #8fbcbb #88c0d0 #81a1c1 #5e81ac, aurora #bf616a #d08770 #ebcb8b #a3be8c #b48ead
bar=#3b4252 fg=#d8dee9 dim=#7b88a1 cur=#88c0d0 border=#434c5e

case $session in
  1) sstyle='bg=#4c566a,fg=#8fbcbb,bold' sname='frost block' ;;
  2) sstyle='bg=#5e81ac,fg=#eceff4,bold' sname='blue block' ;;
  3) sstyle='fg=#b48ead,bold'            sname='purple text' ;;
esac
case $bell in
  1) bstyle='bg=#b48ead,fg=#2e3440,bold' bname='purple' ;;
  2) bstyle='bg=#bf616a,fg=#eceff4,bold' bname='soft red' ;;
  3) bstyle='bg=#d08770,fg=#2e3440,bold' bname='orange' ;;
esac

cat > "$base/current.conf" <<CONF
set -g status on
set -g status-position bottom
set -g status-justify left
set -g status-style 'bg=$bar,fg=$fg'
set -g status-left-length 40
set -g status-right-length 60
set -g status-left '#[$sstyle] #S #[default] '
set -g status-right '#[fg=$dim]#(whoami)@#h  #[fg=$fg]%-m/%-d %a %H:%M '
set -g window-status-separator ''
set -g window-status-format ' #I:#W#{?window_bell_flag, !,} '
set -g window-status-current-format '#[fg=$cur,bold] #I:#W '
set -g window-status-style 'fg=$dim'
set -g window-status-current-style 'default'
set -g window-status-bell-style '$bstyle'
set -g message-style 'bg=#4c566a,fg=#eceff4'
set -g mode-style 'bg=#4c566a,fg=#eceff4'
set -g pane-border-lines single
set -g pane-border-style 'fg=$border'
set -g pane-active-border-style 'fg=$cur'
set -g pane-border-status $([[ $titles == on ]] && echo top || echo off)
set -g pane-border-format '#{?pane_active,#[fg=$cur bold],#[fg=$dim]} #{pane_current_command}#{?#{!=:#{pane_title},#{host}},: #{pane_title},} '
CONF

tmux -L "$sock" source-file "$base/current.conf" \; \
  display-message -d 3000 "PROTOTYPE  session: $session $sname  /  bell: $bell $bname  /  border titles: $titles    [Ctrl-t N, Ctrl-t A, Ctrl-t T]"

# Show the bell style on a window that is not on screen.
if [[ $what == bell || $what == bell-again || -z $what ]]; then
  tty=$(tmux -L "$sock" display -p -t demo:1.0 '#{pane_tty}')
  (sleep 0.5; printf '\a' > "$tty") &
fi
EOF
chmod +x "$base/apply.sh"

# Base config: the decisions so far, not part of the question.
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
bind N run-shell "bash '$base/apply.sh' $sock session"
bind A run-shell "bash '$base/apply.sh' $sock bell"
bind T run-shell "bash '$base/apply.sh' $sock titles"
bind B run-shell "bash '$base/apply.sh' $sock bell-again"
EOF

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
