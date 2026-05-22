#!/usr/bin/env bash
# tool-hook.sh — Hook PostToolUse
# Lit le JSON stdin envoyé par Claude Code, extrait tool_name, target file et agent_id,
# puis appelle agent-status.sh (working) et loop-detector.sh.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# Lire le JSON depuis stdin (Claude Code le passe en JSON sur stdin)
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
PY=$(find_python || true)
if [ -n "$PY" ] && [ -n "$INPUT" ]; then
    PARSED=$(echo "$INPUT" | "$PY" -c "
import sys, json
try:
    d = json.load(sys.stdin)
    tool = d.get('tool_name', 'unknown')
    inp = d.get('tool_input', {})
    if tool == 'Bash':
        target = inp.get('command', 'unknown')[:60]
    else:
        target = (
            inp.get('file_path') or
            inp.get('path') or
            inp.get('notebook_path') or
            inp.get('pattern') or
            'unknown'
        )
    # Cherche l'agent_id dans le JSON (plusieurs champs possibles)
    agent = (
        d.get('agent_id') or
        d.get('agentId') or
        d.get('agent_name') or
        d.get('name') or
        ''
    )
    print(tool + '|' + str(target) + '|' + agent)
except Exception:
    print('unknown|unknown|')
" 2>/dev/null)
    ACTION="${PARSED%%|*}"
    rest="${PARSED#*|}"
    TARGET_FILE="${rest%%|*}"
    AGENT_ID_FROM_JSON="${rest##*|}"
else
    ACTION="unknown"
    TARGET_FILE="unknown"
    AGENT_ID_FROM_JSON=""
fi

# Priorité : var d'env > JSON > CLAUDE_AGENT_ID > fallback "orchestrator"
export AGENT_ID="${AGENT_ID:-${CLAUDE_AGENT_ID:-${AGENT_ID_FROM_JSON:-orchestrator}}}"
export ACTION="${ACTION:-unknown}"
export TARGET_FILE="${TARGET_FILE:-unknown}"

# Marquer l'agent comme "working" dès qu'il utilise un outil
bash "$SCRIPT_DIR/agent-status.sh" working

# Vérifier les boucles
bash "$SCRIPT_DIR/loop-detector.sh"
