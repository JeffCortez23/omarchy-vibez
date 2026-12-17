#!/usr/bin/env bash
# Launcher for omarchy-vibez with systemd-managed persistent tmux supervisor
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUPERVISOR="$SCRIPT_DIR/vibez-supervisor.sh"
MODE="${1:---terminal}"

if [ "$MODE" = "--stop" ] || [ "$MODE" = "stop" ]; then
    tmux kill-session -t vibez 2>/dev/null || true
    systemctl --user stop omarchy-vibez-session 2>/dev/null || true
    exit 0
fi

if ! tmux has-session -t vibez 2>/dev/null; then
    tmux_cmd=(tmux new-session -d -s vibez "bash '$SUPERVISOR'")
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
        exec "$term" -e tmux attach-session -t vibez
    fi
done

if command -v xdg-terminal-exec >/dev/null 2>&1; then
    exec xdg-terminal-exec tmux attach-session -t vibez
fi

exec tmux attach-session -t vibez
