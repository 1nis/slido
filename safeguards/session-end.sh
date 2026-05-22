#!/usr/bin/env bash
# session-end.sh — Hook Stop declenche a chaque fin de tour Claude.
# Pure bash, ZERO appel LLM. Idempotent, silencieux, exit 0 TOUJOURS.
# Cross-platform Git Bash (Windows OK).
#
# Roles:
#  1. Resoudre la racine projet (CLAUDE_PROJECT_DIR > stdin JSON cwd > pwd)
#  2. Lire logs/.session-start (TS=..., SHA=...) avec fallback HEAD
#  3. Calculer le diff git (stat, name-only, log)
#  4. Lister les taches Agent Teams modifiees apres .session-start
#  5. Ecrire sessions/_raw/YYYY-MM-DD_HHMM.md
#  6. (Désactivé) Auto-commit/push retiré — déclenché désormais par /save uniquement

set +e

# Lire stdin (JSON Claude Code) sans bloquer
INPUT=$(cat 2>/dev/null || true)

# Detection Python robuste (cf. tool-hook.sh)
find_python() {
    for cmd in python python3; do
        local v
        v=$("$cmd" -c "import sys; print(sys.version_info.major)" 2>/dev/null) || continue
        [[ "$v" == "3" ]] && echo "$cmd" && return 0
    done
    return 1
}
PY=$(find_python || true)

# Extraire cwd du JSON stdin si possible
CWD_FROM_JSON=""
if [ -n "$PY" ] && [ -n "$INPUT" ]; then
    CWD_FROM_JSON=$(echo "$INPUT" | "$PY" -c "
import sys, json
try:
    d = json.load(sys.stdin)
    print(d.get('cwd', '') or '')
except Exception:
    print('')
" 2>/dev/null)
fi

# Resoudre la racine projet : CLAUDE_PROJECT_DIR > JSON cwd > pwd
PROJECT="${CLAUDE_PROJECT_DIR:-}"
if [ -z "$PROJECT" ] && [ -n "$CWD_FROM_JSON" ]; then
    PROJECT="$CWD_FROM_JSON"
fi
if [ -z "$PROJECT" ]; then
    PROJECT="$(pwd)"
fi

# Normaliser : supprimer trailing slash
PROJECT="${PROJECT%/}"

LOG_DIR="${PROJECT}/logs"
LOG_FILE="${LOG_DIR}/session-end.log"
mkdir -p "$LOG_DIR" 2>/dev/null

{
    echo "==== $(date '+%Y-%m-%d %H:%M:%S') session-end.sh run ===="
    echo "[info] PROJECT=$PROJECT"

    # 2. Skip si pas de .git
    if [ ! -d "$PROJECT/.git" ]; then
        echo "[skip] $PROJECT n'est pas un depot git"
        exit 0
    fi

    # 3. Lire .session-start (TS=..., SHA=...)
    SESSION_START_FILE="${PROJECT}/logs/.session-start"
    START_TS=""
    BASE_SHA=""
    if [ -f "$SESSION_START_FILE" ]; then
        # Defense : strip UTF-8 BOM eventuel sur la 1ere ligne (si un editeur ou un launcher l'a ajoute)
        BOM_BYTES=$(printf '﻿')
        FIRST_LINE=1
        while IFS= read -r line || [ -n "$line" ]; do
            if [ "$FIRST_LINE" = "1" ]; then
                line="${line#$BOM_BYTES}"
                FIRST_LINE=0
            fi
            case "$line" in
                TS=*) START_TS="${line#TS=}" ;;
                SHA=*) BASE_SHA="${line#SHA=}" ;;
            esac
        done < "$SESSION_START_FILE"
    fi

    # Fallback : HEAD si pas de SHA
    if [ -z "$BASE_SHA" ]; then
        BASE_SHA=$(git -C "$PROJECT" rev-parse HEAD 2>/dev/null || echo "")
        echo "[warn] .session-start absent ou incomplet, fallback BASE_SHA=$BASE_SHA"
    fi

    if [ -z "$START_TS" ]; then
        START_TS=$(date '+%Y-%m-%d %H:%M:%S')
    fi

    END_TS=$(date '+%Y-%m-%d %H:%M:%S')

    # 4. Calculer les diffs
    DIFF_STAT=""
    DIFF_FILES=""
    DIFF_LOG=""
    if [ -n "$BASE_SHA" ]; then
        DIFF_STAT=$(git -C "$PROJECT" diff --stat "${BASE_SHA}..HEAD" 2>/dev/null | tail -n 200)
        DIFF_FILES=$(git -C "$PROJECT" diff --name-only "${BASE_SHA}..HEAD" 2>/dev/null)
        DIFF_LOG=$(git -C "$PROJECT" log --oneline "${BASE_SHA}..HEAD" 2>/dev/null)
    fi

    # 5. Lister les taches Agent Teams recentes
    AGENT_TASKS=""
    TASKS_DIR="$HOME/.claude/tasks"
    if [ -d "$TASKS_DIR" ] && [ -n "$PY" ]; then
        # Reference temporelle : .session-start (mtime) ou maintenant - 1 jour
        REF_FILE="$SESSION_START_FILE"
        if [ ! -f "$REF_FILE" ]; then
            REF_FILE=""
        fi
        AGENT_TASKS=$(PYTHONIOENCODING=utf-8 "$PY" - "$TASKS_DIR" "$REF_FILE" <<"PYEOF" 2>/dev/null
import os, sys, json, time

tasks_dir = sys.argv[1] if len(sys.argv) > 1 else ""
ref_file = sys.argv[2] if len(sys.argv) > 2 else ""

if not tasks_dir or not os.path.isdir(tasks_dir):
    sys.exit(0)

ref_mtime = 0.0
if ref_file and os.path.isfile(ref_file):
    try:
        ref_mtime = os.path.getmtime(ref_file)
    except Exception:
        ref_mtime = 0.0
if ref_mtime == 0.0:
    ref_mtime = time.time() - 24 * 3600  # 24h fallback

results = []
for root, _dirs, files in os.walk(tasks_dir):
    for fn in files:
        if not fn.endswith('.json'):
            continue
        path = os.path.join(root, fn)
        try:
            if os.path.getmtime(path) < ref_mtime:
                continue
        except Exception:
            continue
        try:
            with open(path, 'r', encoding='utf-8') as f:
                data = json.load(f)
        except Exception:
            continue

        items = data if isinstance(data, list) else [data]
        for item in items:
            if not isinstance(item, dict):
                continue
            status = item.get('status', '?') or '?'
            title = (
                item.get('title')
                or item.get('subject')
                or item.get('name')
                or item.get('description', '')[:80]
                or '(untitled)'
            )
            assignee = (
                item.get('assignee')
                or item.get('owner')
                or item.get('agent')
                or item.get('agentId')
                or ''
            )
            results.append((status, str(title)[:120], str(assignee)))

seen = set()
for s, t, a in results:
    key = (s, t, a)
    if key in seen:
        continue
    seen.add(key)
    line = f"- [{s}] {t}"
    if a:
        line += f" (@{a})"
    print(line)
PYEOF
)
    fi

    # 6. Ecrire sessions/_raw/YYYY-MM-DD_HHMM.md
    RAW_DIR="${PROJECT}/sessions/_raw"
    mkdir -p "$RAW_DIR" 2>/dev/null
    STAMP=$(date '+%Y-%m-%d_%H%M')
    OUT_FILE="${RAW_DIR}/${STAMP}.md"

    {
        echo "# Raw session log — ${END_TS}"
        echo ""
        echo "- Start: ${START_TS}"
        echo "- End: ${END_TS}"
        echo "- Project: ${PROJECT}"
        echo "- Base SHA: ${BASE_SHA:-<none>}"
        echo ""
        echo "## Files changed"
        echo ""
        echo '```'
        if [ -n "$DIFF_FILES" ]; then
            echo "$DIFF_FILES"
        else
            echo "(no changes)"
        fi
        echo '```'
        echo ""
        echo "## git diff --stat"
        echo ""
        echo '```'
        if [ -n "$DIFF_STAT" ]; then
            echo "$DIFF_STAT"
        else
            echo "(no changes)"
        fi
        echo '```'
        echo ""
        echo "## Commits during session"
        echo ""
        echo '```'
        if [ -n "$DIFF_LOG" ]; then
            echo "$DIFF_LOG"
        else
            echo "(no commits)"
        fi
        echo '```'
        echo ""
        echo "## Agent Teams tasks touched"
        echo ""
        if [ -n "$AGENT_TASKS" ]; then
            echo "$AGENT_TASKS"
        else
            echo "_(none)_"
        fi
        echo ""
    } > "$OUT_FILE" 2>/dev/null

    echo "[ok] raw log -> $OUT_FILE"

    # 7. (Desactive) Le commit/push est desormais declenche explicitement
    #    par la slash command /save (.claude/commands/save.md).
    #    Le Stop hook ne fait plus que capturer le log brut ci-dessus.
    echo "[info] auto-commit desactive -- utiliser /save pour commit + push"
} >> "$LOG_FILE" 2>&1

exit 0
