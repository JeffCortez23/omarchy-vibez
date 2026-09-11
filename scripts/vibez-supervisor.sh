#!/usr/bin/env bash
# Dedicated supervisor loop for vibez running inside tmux
set -u

LOG_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/vibez"
LOG_FILE="$LOG_DIR/vibez.log"
mkdir -p "$LOG_DIR"

cleanup_helpers() {
    # Only kill exact process name vibez-helper, never pattern match command lines
    pkill -x vibez-helper 2>/dev/null || true
}

trap cleanup_helpers EXIT

while true; do
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Starting vibez..." >> "$LOG_FILE"
    
    # Run vibez with --no-update so it doesn't self-restart or exit during update checks
    vibez --no-update 2>> "$LOG_FILE"
    rc=$?
    
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] vibez exited with code $rc" >> "$LOG_FILE"
    cleanup_helpers

    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Supervisor restarting vibez in 2s..." >> "$LOG_FILE"
    sleep 2
done
