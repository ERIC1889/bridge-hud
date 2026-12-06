#!/bin/bash
# Usage: measure-cpu.sh <seconds>
# Average CPU% of the app plus its web process (pids from the last "start" log line),
# sampled every 2 s with top; the first sample (a since-launch average) is dropped.
set -euo pipefail
SECS="${1:?usage: measure-cpu.sh <seconds>}"
LOG="$HOME/Library/Logs/BridgeHUD/hud.log"

START="$(grep ' start pid=' "$LOG" | tail -1 || true)"
APP_PID="$(sed -n 's/.* start pid=\([0-9][0-9]*\).*/\1/p' <<<"$START")"
WEB_PID="$(sed -n 's/.* web=\([0-9][0-9]*\).*/\1/p' <<<"$START")"
if [ -z "$APP_PID" ] || [ -z "$WEB_PID" ] || [ "$WEB_PID" = 0 ]; then
    echo "error: no usable start line in $LOG" >&2
    exit 1
fi
kill -0 "$APP_PID" 2>/dev/null || { echo "error: pid $APP_PID is not running" >&2; exit 1; }

SAMPLES=$(( SECS / 2 + 1 ))
SUM="$(top -l "$SAMPLES" -s 2 -stats pid,cpu | awk -v a="$APP_PID" -v w="$WEB_PID" '
    $1 == "PID" { n++; next }
    n > 1 && ($1 == a || $1 == w) { sum[$1] += $2 }
    END { if (n < 2) exit 1; printf "%.1f", (sum[a] + sum[w]) / (n - 1) }')"

# Last state logged since that start line (the app starts out visible).
STATE="$(awk '/ start pid=/ { s = "" } match($0, /visible=(true|false)/) { s = substr($0, RSTART, RLENGTH) } END { print s }' "$LOG")"
echo "avg_cpu_sum=$SUM ${STATE:-visible=true}"
