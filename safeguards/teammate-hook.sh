#!/usr/bin/env bash
# teammate-hook.sh — Wrapper pour hooks TeammateIdle / TaskCompleted
# Lit le JSON stdin de Claude Code, extrait l'agent_id,
# puis appelle les scripts de safeguard avec les bonnes variables.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

# Lire le JSON envoyé par Claude Code sur stdin
INPUT=$(cat 2>/dev/null || true)

# Détection Python robuste : vérifie l'exécution réelle (évite l'alias MS Store Windows)
find_python() {
    for cmd in python python3; do
        local v
        v=$("$cmd" -c "import sys; print(sys.version_info.major)" 2>/dev/null) || continue
        [[ "$v" == "3" ]] && echo "$cmd" && return 0
    done
    return 1
}

# Extraire l'identifiant de l'agent depuis le JSON
PY=$(find_python || true)
if [ -n "$PY" ] && [ -n "$INPUT" ]; then
    PARSED_ID=$(echo "$INPUT" | "$PY" -c "
import sys, json
try:
    d = json.load(sys.stdin)
    # Claude Code peut utiliser 'from', 'agent_id', ou 'agentId'
    agent = d.get('from') or d.get('agent_id') or d.get('agentId') or ''
    print(agent)
except Exception:
    print('')
" 2>/dev/null)
    AGENT_ID="${PARSED_ID:-${AGENT_ID:-orchestrator}}"
else
    AGENT_ID="${AGENT_ID:-orchestrator}"
fi

export AGENT_ID
export ACTION="${HOOK_EVENT_NAME:-teammate_event}"
export TARGET_FILE="—"

# Dispatche les appels selon les arguments reçus
for cmd in "$@"; do
    case "$cmd" in
        status-idle)   bash "$SCRIPT_DIR/agent-status.sh" idle     ;;
        status-done)   bash "$SCRIPT_DIR/agent-status.sh" completed ;;
        loop-check)    bash "$SCRIPT_DIR/loop-detector.sh"          ;;
        budget-check)  bash "$SCRIPT_DIR/token-budget.sh" --check   ;;
    esac
done
