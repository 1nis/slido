#!/usr/bin/env bash
# Agent Status Hook — écrit l'état de l'agent pour le dashboard de monitoring
# Ne jamais exit 1 — ce hook ne doit pas bloquer l'orchestration

# --- Lecture des variables d'environnement avec fallbacks ---
AGENT_ID="${AGENT_ID:-unknown}"
ACTION="${ACTION:-}"
TARGET_FILE="${TARGET_FILE:-}"
TIMESTAMP="$(date '+%Y-%m-%d %H:%M:%S')"
PROGRESS=0

# --- Détermination du statut ---
# Priorité : argument $1 > HOOK_EVENT_NAME > ACTION
if [ -n "$1" ]; then
  EVENT="$1"
elif [ -n "$HOOK_EVENT_NAME" ]; then
  EVENT="$HOOK_EVENT_NAME"
else
  EVENT=""
fi

case "$EVENT" in
  idle)
    STATUS="idle"
    ;;
  completed)
    STATUS="completed"
    ;;
  working)
    STATUS="working"
    ;;
  TeammateIdle)
    STATUS="idle"
    ;;
  TaskCompleted)
    STATUS="completed"
    ;;
  *)
    # Fallback via ACTION
    if [ -z "$ACTION" ] || echo "$ACTION" | grep -qi "TaskCompleted"; then
      STATUS="idle"
    else
      STATUS="working"
    fi
    ;;
esac

# --- Création du dossier logs/agents/ si absent ---
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
LOG_DIR="${PROJECT_ROOT}/logs/agents"

mkdir -p "$LOG_DIR" 2>/dev/null || true

# --- Écriture du fichier .status ---
STATUS_FILE="${LOG_DIR}/${AGENT_ID}.status"

cat > "$STATUS_FILE" <<EOF
STATUS=${STATUS}
AGENT_ID=${AGENT_ID}
LAST_ACTION=${ACTION}
TARGET_FILE=${TARGET_FILE}
TIMESTAMP=${TIMESTAMP}
PROGRESS=${PROGRESS}
EOF

exit 0
