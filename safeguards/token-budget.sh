#!/usr/bin/env bash
# ============================================================================
#  Token Budget Monitor
#  Usage: ./token-budget.sh [--check|--set-budget N|--status]
# ============================================================================
set -euo pipefail

CONFIG_FILE="${PWD}/safeguards/.token-config"
LOG_DIR="${PWD}/logs"
mkdir -p "$LOG_DIR" "$(dirname "$CONFIG_FILE")"

DEFAULT_BUDGET=500000
WARN_THRESHOLD=80
STOP_THRESHOLD=100

[ -f "$CONFIG_FILE" ] && source "$CONFIG_FILE"
BUDGET="${TOKEN_BUDGET:-$DEFAULT_BUDGET}"

get_token_usage() {
    if command -v rtk &>/dev/null; then
        # Priorité : rtk usage (consommation réelle) → rtk stats → rtk gain (économies, moins précis)
        local usage
        usage=$(rtk usage 2>/dev/null | grep -oE '[0-9,]+\s*tokens?' | head -1 | tr -d ',' | grep -oE '[0-9]+' || true)
        if [ -z "$usage" ] || [ "$usage" = "0" ]; then
            usage=$(rtk stats 2>/dev/null | grep -oE '[0-9,]+\s*tokens?' | head -1 | tr -d ',' | grep -oE '[0-9]+' || true)
        fi
        if [ -z "$usage" ] || [ "$usage" = "0" ]; then
            # Fallback sur rtk gain (économies RTK, pas la consommation réelle)
            usage=$(rtk gain 2>/dev/null | grep -oE '[0-9,]+\s*tokens?' | head -1 | tr -d ',' | grep -oE '[0-9]+' || echo "0")
        fi
        echo "${usage:-0}"
    else
        echo "0"
    fi
}

show_status() {
    echo "╔══════════════════════════════════════╗"
    echo "║       TOKEN BUDGET MONITOR           ║"
    echo "╠══════════════════════════════════════╣"
    local usage=$(get_token_usage)
    printf "║ Budget     : %'d tokens\n" "$BUDGET"
    printf "║ Consommés  : %'d tokens\n" "$usage"
    echo "║ Alerte     : ${WARN_THRESHOLD}%"
    echo "║ Stop       : ${STOP_THRESHOLD}%"
    echo "╚══════════════════════════════════════╝"
    if command -v rtk &>/dev/null; then
        echo ""; rtk usage 2>/dev/null | sed 's/^/  /' || rtk gain 2>/dev/null | sed 's/^/  /' || echo "  (pas encore de données)"
    else
        echo ""; echo "  ⚠️ RTK non installé"
    fi
}

check_budget() {
    local usage=$(get_token_usage)
    local percent=0
    [ "$BUDGET" -gt 0 ] && [ "$usage" -gt 0 ] && percent=$((usage * 100 / BUDGET))
    if [ "$percent" -ge "$STOP_THRESHOLD" ]; then
        echo "🔴 BUDGET DÉPASSÉ ($percent%)"
        echo "$(date '+%Y-%m-%d %H:%M:%S')|ALERT|BUDGET_EXCEEDED|${percent}%" >> "$LOG_DIR/token-budget.log"
        exit 2
    elif [ "$percent" -ge "$WARN_THRESHOLD" ]; then
        echo "🟡 ATTENTION : $percent% du budget consommé"
        echo "$(date '+%Y-%m-%d %H:%M:%S')|WARN|BUDGET_HIGH|${percent}%" >> "$LOG_DIR/token-budget.log"
    fi
    exit 0
}

case "${1:-status}" in
    --check)      check_budget ;;
    --set-budget) echo "TOKEN_BUDGET=${2:-$DEFAULT_BUDGET}" > "$CONFIG_FILE"; echo "✅ Budget: ${2:-$DEFAULT_BUDGET} tokens" ;;
    *)            show_status ;;
esac
