#!/usr/bin/env bash
# Launcher for omarchy-vibez with an isolated tmux socket and systemd user unit
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUPERVISOR="$SCRIPT_DIR/vibez-supervisor.sh"
TMUX_SOCKET="omarchy-vibez"
SESSION_NAME="vibez"
MODE="${1:---terminal}"

tmux_vibez() {
    tmux -L "$TMUX_SOCKET" "$@"
}

if [ "$MODE" = "--stop" ] || [ "$MODE" = "stop" ]; then
    tmux_vibez kill-session -t "$SESSION_NAME" 2>/dev/null || true
    systemctl --user stop omarchy-vibez-session 2>/dev/null || true
    exit 0
fi

if ! tmux_vibez has-session -t "$SESSION_NAME" 2>/dev/null; then
    tmux_cmd=(tmux -L "$TMUX_SOCKET" new-session -d -s "$SESSION_NAME" "bash '$SUPERVISOR'")
    if command -v systemd-run >/dev/null 2>&1; then
        systemd-run --user --unit=omarchy-vibez-session --remain-after-exit "${tmux_cmd[@]}" 2>/dev/null || "${tmux_cmd[@]}"
    else
        "${tmux_cmd[@]}"
    fi
    sleep 0.5
fi

if [ "$MODE" = "--daemon" ] || [ "$MODE" = "daemon" ]; then
    exit 0
fi

for term in ghostty alacritty kitty foot; do
    if command -v "$term" >/dev/null 2>&1; then
        exec "$term" -e tmux -L "$TMUX_SOCKET" attach-session -t "$SESSION_NAME"
    fi
done

if command -v xdg-terminal-exec >/dev/null 2>&1; then
    exec xdg-terminal-exec tmux -L "$TMUX_SOCKET" attach-session -t "$SESSION_NAME"
fi

exec tmux -L "$TMUX_SOCKET" attach-session -t "$SESSION_NAME"
