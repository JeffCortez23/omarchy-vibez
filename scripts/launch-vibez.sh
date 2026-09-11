#!/usr/bin/env bash
# Supervisor launcher for vibez in Omarchy
# Ensures vibez runs under tmux with persistent logging and automatic restart on crash.

set -euo pipefail

LOG_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/vibez"
LOG_FILE="$LOG_DIR/vibez.log"
mkdir -p "$LOG_DIR"

SUPERVISOR_SCRIPT=$(cat <<'EOF'
export GOTRACEBACK=all
LOG_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/vibez"
LOG_FILE="$LOG_DIR/vibez.log"
mkdir -p "$LOG_DIR"

while true; do
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Starting vibez..." >> "$LOG_FILE"
    vibez 2>> "$LOG_FILE"
    rc=$?
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] vibez exited with code $rc" >> "$LOG_FILE"
    pkill -f vibez-helper 2>/dev/null || true

    if [ "$rc" -eq 0 ]; then
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] vibez closed normally." >> "$LOG_FILE"
        break
    fi

    echo "[$(date '+%Y-%m-%d %H:%M:%S')] vibez crashed/terminated (code $rc). Restarting in 2s..." >> "$LOG_FILE"
    sleep 2
done
EOF
)

if command -v tmux >/dev/null 2>&1; then
    if ! tmux has-session -t vibez 2>/dev/null; then
        tmux new-session -d -s vibez "bash -c $(printf '%q' "$SUPERVISOR_SCRIPT")"
    fi
    uwsm app -- ghostty -e tmux attach-session -t vibez \
      || uwsm app -- alacritty -e tmux attach-session -t vibez \
      || uwsm app -- kitty -e tmux attach-session -t vibez \
      || uwsm app -- foot -e tmux attach-session -t vibez \
      || xdg-terminal-exec tmux attach-session -t vibez \
      || ghostty -e tmux attach-session -t vibez \
      || tmux attach-session -t vibez
else
    uwsm app -- ghostty -e bash -c "$SUPERVISOR_SCRIPT" \
      || uwsm app -- alacritty -e bash -c "$SUPERVISOR_SCRIPT" \
      || uwsm app -- kitty -e bash -c "$SUPERVISOR_SCRIPT" \
      || uwsm app -- foot -e bash -c "$SUPERVISOR_SCRIPT" \
      || xdg-terminal-exec bash -c "$SUPERVISOR_SCRIPT" \
      || bash -c "$SUPERVISOR_SCRIPT"
fi
