#!/usr/bin/env bash
# Launcher for omarchy-vibez with systemd-managed persistent tmux supervisor
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUPERVISOR="$SCRIPT_DIR/vibez-supervisor.sh"

MODE="${1:---terminal}"

ensure_session() {
    if ! tmux has-session -t vibez 2>/dev/null; then
        # Launch tmux in an independent systemd user unit so it is never killed
        # when an attached terminal window (Ghostty/Alacritty) or script scope exits.
        if command -v systemd-run >/dev/null 2>&1; then
            systemd-run --user --unit=omarchy-vibez-session --remain-after-exit \
                tmux new-session -d -s vibez "bash '$SUPERVISOR'" 2>/dev/null || \
                tmux new-session -d -s vibez "bash '$SUPERVISOR'"
        else
            tmux new-session -d -s vibez "bash '$SUPERVISOR'"
        fi
        sleep 0.5
    fi
}

if [ "$MODE" = "--stop" ] || [ "$MODE" = "stop" ]; then
    tmux kill-session -t vibez 2>/dev/null || true
    systemctl --user stop omarchy-vibez-session 2>/dev/null || true
    pkill -x vibez-helper 2>/dev/null || true
    exit 0
fi

ensure_session

if [ "$MODE" = "--daemon" ] || [ "$MODE" = "daemon" ]; then
    exit 0
fi

# Attach terminal
if command -v ghostty >/dev/null 2>&1; then
    exec ghostty -e tmux attach-session -t vibez
elif command -v alacritty >/dev/null 2>&1; then
    exec alacritty -e tmux attach-session -t vibez
elif command -v kitty >/dev/null 2>&1; then
    exec kitty -e tmux attach-session -t vibez
elif command -v foot >/dev/null 2>&1; then
    exec foot -e tmux attach-session -t vibez
elif command -v xdg-terminal-exec >/dev/null 2>&1; then
    exec xdg-terminal-exec tmux attach-session -t vibez
else
    exec tmux attach-session -t vibez
fi
