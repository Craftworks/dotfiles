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
#   bash run.sh samples  print every candidate as a mock status line
#   bash run.sh clean    end it and delete ~/.cache/tmux-prototype-79
#
# Keys (prefix is Ctrl-t, as decided in #70; capital letters need Shift):
#   Ctrl-t N   next session-name style (numbers as in `bash run.sh samples`)
#   Ctrl-t A   next bell style; rings the bell in window agent-2 so the mark shows
#   Ctrl-t T   pane-border titles on/off (a program's own title, else its name)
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

# Candidates, "background foreground": nord colours only; "-" = no background.
# polar night #2e3440 #3b4252 #434c5e #4c566a, snow #d8dee9 #eceff4,
# frost #8fbcbb #88c0d0 #81a1c1 #5e81ac, aurora #bf616a #d08770 #ebcb8b #a3be8c #b48ead
session_styles=(
  "#4c566a #8fbcbb"   #  1 frost on grey
  "#5e81ac #eceff4"   #  2 white on blue
  "- #b48ead"         #  3 purple text
  "#434c5e #88c0d0"   #  4 cyan on dark grey
  "#4c566a #a3be8c"   #  5 green on grey
  "#4c566a #b48ead"   #  6 purple on grey
  "#4c566a #ebcb8b"   #  7 yellow on grey
  "#81a1c1 #2e3440"   #  8 dark on light blue
  "#8fbcbb #2e3440"   #  9 dark on frost
  "#a3be8c #2e3440"   # 10 dark on green
  "#b48ead #2e3440"   # 11 dark on purple
  "- #a3be8c"         # 12 green text
)
bell_styles=(
  "#b48ead #2e3440"   #  1 dark on purple
  "#bf616a #eceff4"   #  2 white on red
  "#d08770 #2e3440"   #  3 dark on orange
  "#5e81ac #eceff4"   #  4 white on blue
  "#a3be8c #2e3440"   #  5 dark on green
  "#4c566a #ebcb8b"   #  6 yellow on grey
  "#4c566a #d08770"   #  7 orange on grey
  "#4c566a #bf616a"   #  8 red on grey
  "#4c566a #b48ead"   #  9 purple on grey
  "- #d08770"         # 10 orange text
  "- #bf616a"         # 11 red text
  "#81a1c1 #2e3440"   # 12 dark on light blue
)

# rgb HEX: an SGR colour argument; with SAMPLE_256=1, the 256-colour index
# tmux falls back to (colour_find_rgb in tmux's colour.c).
rgb() {
  local h=${1#\#} r g b
  r=$((16#${h:0:2})) g=$((16#${h:2:2})) b=$((16#${h:4:2}))
  if [[ -z ${SAMPLE_256:-} ]]; then printf '2;%d;%d;%d' $r $g $b; return; fi
  local q=(0 95 135 175 215 255) qr qg qb v
  for v in r g b; do
    local x=${!v} c; if ((x < 48)); then c=0; elif ((x < 114)); then c=1; else c=$(((x - 35) / 40)); fi
    printf -v "q$v" %d $c
  done
  local cr=${q[$qr]} cg=${q[$qg]} cb=${q[$qb]} avg gi gv
  avg=$(((r + g + b) / 3)); if ((avg > 238)); then gi=23; else gi=$(((avg - 3) / 10)); fi; gv=$((8 + 10 * gi))
  local dc=$(((cr-r)**2 + (cg-g)**2 + (cb-b)**2)) dg=$(((gv-r)**2 + (gv-g)**2 + (gv-b)**2))
  if ((cr == r && cg == g && cb == b)) || ((dc <= dg)); then printf '5;%d' $((16 + 36*qr + 6*qg + qb)); else printf '5;%d' $((232 + gi)); fi
}
# block BG FG TEXT [BARBG]: TEXT in the style, ending on the bar colour.
block() {
  local on
  if [[ $1 == - ]]; then on="\e[48;$(rgb "$4")m\e[1;38;$(rgb "$2")m"
  else on="\e[1;48;$(rgb "$1");38;$(rgb "$2")m"; fi
  printf '%b%s\e[0m\e[48;%sm' "$on" "$3" "$(rgb "$4")"
}
# sample_bar SESSION-STYLE BELL-STYLE: a mock of the status line.
sample_bar() {
  local bar='#3b4252' fg='#d8dee9' dim='#7b88a1' cur='#88c0d0' sb sf bb bf
  read -r sb sf <<<"$1"; read -r bb bf <<<"$2"
  printf '\e[48;%sm' "$(rgb $bar)"
  block "$sb" "$sf" ' demo ' "$bar"
  printf ' \e[1;38;%sm 0:main \e[0m\e[48;%sm' "$(rgb $cur)" "$(rgb $bar)"
  block "$bb" "$bf" ' 1:agent-2 ! ' "$bar"
  printf '\e[38;%sm 2:agent-3 %18s claude@dev  \e[38;%sm19(Sat) 20:14:39 \e[0m\n' "$(rgb $dim)" '' "$(rgb $fg)"
}
if [[ ${1:-} == samples ]]; then
  echo "Session name (bell fixed at 1):"
  for i in "${!session_styles[@]}"; do printf ' %2d  ' $((i + 1)); sample_bar "${session_styles[$i]}" "${bell_styles[0]}"; done
  echo
  echo "Bell mark on agent-2 (session name fixed at 1):"
  for i in "${!bell_styles[@]}"; do printf ' %2d  ' $((i + 1)); sample_bar "${session_styles[0]}" "${bell_styles[$i]}"; done
  echo
  echo "Chosen (session 2, bell 10): 24-bit, then what tmux sends a 256-colour terminal:"
  printf ' 24  '; sample_bar "${session_styles[1]}" "${bell_styles[9]}"
  printf ' 256 '; SAMPLE_256=1 sample_bar "${session_styles[1]}" "${bell_styles[9]}"
  exit
fi

tmux -L "$sock" kill-server 2>/dev/null || true
rm -rf "$base"
if [[ ${1:-} == clean ]]; then
  echo "prototype: cleaned up"
  exit
fi
[[ $# -eq 0 ]] || die "usage: bash run.sh [samples | clean]"
[[ -z ${TMUX:-} ]] || die "run this outside tmux (an iTerm2 tmux -CC tab is fine)"

mkdir -p "$base/practice/src"
declare -p session_styles bell_styles > "$base/candidates.sh"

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
source "$base/candidates.sh"
session=$(st session 2) bell=$(st bell 10) titles=$(st titles off)
case $what in
  session) session=$(( session % ${#session_styles[@]} + 1 )) ;;
  bell) bell=$(( bell % ${#bell_styles[@]} + 1 )) ;;
  titles) [[ $titles == on ]] && titles=off || titles=on ;;
esac
echo "$session" > "$base/session"; echo "$bell" > "$base/bell"; echo "$titles" > "$base/titles"

# nord: polar night #2e3440 #3b4252 #434c5e #4c566a, snow #d8dee9 #eceff4,
# frost #8fbcbb #88c0d0 #81a1c1 #5e81ac, aurora #bf616a #d08770 #ebcb8b #a3be8c #b48ead
bar=#3b4252 fg=#d8dee9 dim=#7b88a1 cur=#88c0d0 border=#434c5e

style() { local b f; read -r b f <<<"$1"; [[ $b == - ]] && echo "fg=$f,bold" || echo "bg=$b,fg=$f,bold"; }
sstyle=$(style "${session_styles[$((session - 1))]}")
bstyle=$(style "${bell_styles[$((bell - 1))]}")

cat > "$base/current.conf" <<CONF
set -g status on
set -g status-position bottom
set -g status-justify left
set -g status-style 'bg=$bar,fg=$fg'
set -g status-left-length 40
set -g status-right-length 60
set -g status-left '#[$sstyle] #S #[default] '
# The weekday comes from date(1) in the C locale, so it reads Sat whatever
# the server's locale; seconds need a refresh every second.
set -g status-interval 1
set -g status-right '#[fg=$dim]#(whoami)@#h  #[fg=$fg]#(LC_ALL=C date "+%%-d(%%a) %%H:%%M:%%S") '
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
# The title a program set (agents do), else the command name; the host name
# and bash's user@host do not count as a title.
set -g pane-border-format '#{?pane_active,#[fg=$cur bold],#[fg=$dim]} #{?#{||:#{==:#{pane_title},#{host}},#{m:*@*,#{pane_title}}},#{pane_current_command},#{pane_title}} '
CONF

tmux -L "$sock" source-file "$base/current.conf" \; \
  display-message -d 3000 "PROTOTYPE  session: $session  /  bell: $bell  /  border titles: $titles    [Ctrl-t N, Ctrl-t A, Ctrl-t T]"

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
