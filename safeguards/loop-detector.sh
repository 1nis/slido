#!/usr/bin/env bash
# ============================================================================
#  Anti-Loop Detector — Hook pour Claude Code
#  Détecte quand un agent répète les mêmes actions en boucle.
#  Exit: 0 = OK | 2 = boucle détectée
# ============================================================================
set -euo pipefail

LOG_DIR="${PWD}/logs"
LOOP_LOG="$LOG_DIR/loop-detector.log"
MAX_IDENTICAL_ACTIONS=5
MAX_PING_PONG=3
WINDOW_MINUTES=10

mkdir -p "$LOG_DIR"

TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')
AGENT_ID="${AGENT_ID:-unknown}"
ACTION="${ACTION:-unknown}"
TARGET_FILE="${TARGET_FILE:-unknown}"

log_action() {
    echo "$TIMESTAMP|$AGENT_ID|$ACTION|$TARGET_FILE" >> "$LOOP_LOG"
}

check_self_loop() {
    [ ! -f "$LOOP_LOG" ] && return 0
    local count
    count=$(tail -50 "$LOOP_LOG" | grep "^.*|${AGENT_ID}|${ACTION}|${TARGET_FILE}$" | wc -l | tr -d ' ')
    if [ "$count" -ge "$MAX_IDENTICAL_ACTIONS" ]; then
        echo "🔴 BOUCLE : '$AGENT_ID' a fait '$ACTION' sur '$TARGET_FILE' $count fois."
        echo "$TIMESTAMP|ALERT|SELF_LOOP|$AGENT_ID:$ACTION:$TARGET_FILE:$count" >> "$LOOP_LOG"
        return 1
    fi
    return 0
}

check_ping_pong() {
    [ ! -f "$LOOP_LOG" ] && return 0
    local recent_agents
    recent_agents=$(tail -20 "$LOOP_LOG" | grep "|${TARGET_FILE}$" | cut -d'|' -f2 | tail -10)
    [ -z "$recent_agents" ] && return 0
    local prev="" prev_prev="" alternations=0
    while IFS= read -r agent; do
        if [ -n "$prev_prev" ] && [ "$agent" = "$prev_prev" ] && [ "$agent" != "$prev" ]; then
            alternations=$((alternations + 1))
        fi
        prev_prev="$prev"
        prev="$agent"
    done <<< "$recent_agents"
    if [ "$alternations" -ge "$MAX_PING_PONG" ]; then
        echo "🔴 PING-PONG : Deux agents modifient '$TARGET_FILE' en boucle ($alternations x)."
        echo "$TIMESTAMP|ALERT|PING_PONG|$TARGET_FILE:$alternations" >> "$LOOP_LOG"
        return 1
    fi
    return 0
}

check_action_flood() {
    [ ! -f "$LOOP_LOG" ] && return 0
    local count
    count=$(tail -100 "$LOOP_LOG" | grep "|${AGENT_ID}|" | wc -l | tr -d ' ')
    if [ "$count" -ge 50 ]; then
        echo "🔴 FLOOD : '$AGENT_ID' → $count actions récentes."
        echo "$TIMESTAMP|ALERT|FLOOD|$AGENT_ID:$count" >> "$LOOP_LOG"
        return 1
    fi
    return 0
}

log_action

ALERT=0
check_self_loop    || ALERT=1
check_ping_pong    || ALERT=1
check_action_flood || ALERT=1

if [ "$ALERT" -eq 1 ]; then
    echo "⛔ Arrêt recommandé pour '$AGENT_ID'. Logs : $LOOP_LOG"
    exit 2
fi
exit 0
