#!/usr/bin/env bash
# Dedicated supervisor loop for vibez running inside tmux
set -u

LOG_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/vibez"
LOG_FILE="$LOG_DIR/vibez.log"
mkdir -p "$LOG_DIR"

while true; do
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Starting vibez..." >> "$LOG_FILE"
    vibez --no-update 2>> "$LOG_FILE"
    rc=$?
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] vibez exited with code $rc" >> "$LOG_FILE"

    # Respect clean user exit (:q); only auto-restart on unexpected crashes
    if [ "$rc" -eq 0 ]; then
        break
    fi

    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Supervisor restarting vibez in 2s..." >> "$LOG_FILE"
    sleep 2
done
