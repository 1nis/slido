#!/usr/bin/env bash
# ============================================================================
#  Safeguards Status — Vue d'ensemble
# ============================================================================
set -euo pipefail

BOLD='\033[1m' GREEN='\033[0;32m' YELLOW='\033[1;33m' RED='\033[0;31m' CYAN='\033[0;36m' NC='\033[0m'

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ORCH_DIR="$(dirname "$SCRIPT_DIR")"

echo -e "${BOLD}${CYAN}"
echo "╔══════════════════════════════════════╗"
echo "║     🏗️  AI ORCHESTRATOR STATUS       ║"
echo "╚══════════════════════════════════════╝"
echo -e "${NC}"

# ── Outils ────────────────────────────────────────────────────────────────────
echo -e "${BOLD}Outils${NC}"
if command -v claude &>/dev/null; then
    echo -e "  ${GREEN}✅${NC} Claude Code — $(claude --version 2>/dev/null || echo 'installé')"
else
    echo -e "  ${RED}❌${NC} Claude Code — lance ./setup.sh"
fi
if command -v rtk &>/dev/null; then
    echo -e "  ${GREEN}✅${NC} RTK — $(rtk --version 2>/dev/null || echo 'installé')"
else
    echo -e "  ${RED}❌${NC} RTK — lance ./setup.sh"
fi

echo ""

# ── Agents ────────────────────────────────────────────────────────────────────
echo -e "${BOLD}Agents${NC}"
if [ -d "$ORCH_DIR/.claude/agents" ]; then
    for f in "$ORCH_DIR/.claude/agents/"*.md; do
        [ -f "$f" ] && echo -e "  ${GREEN}✅${NC} $(basename "$f" .md)"
    done
fi

echo ""

# ── Skills ────────────────────────────────────────────────────────────────────
echo -e "${BOLD}Skills${NC}"
if [ -d "$ORCH_DIR/.claude/skills" ]; then
    for f in "$ORCH_DIR/.claude/skills/"*.md; do
        [ -f "$f" ] && echo -e "  ${GREEN}✅${NC} $(basename "$f" .md)"
    done
fi

echo ""

# ── Safeguards ────────────────────────────────────────────────────────────────
echo -e "${BOLD}Protections${NC}"
[ -f "$SCRIPT_DIR/loop-detector.sh" ] && echo -e "  ${GREEN}✅${NC} Anti-boucle" || echo -e "  ${RED}❌${NC} Anti-boucle"
[ -f "$SCRIPT_DIR/token-budget.sh" ] && echo -e "  ${GREEN}✅${NC} Budget tokens" || echo -e "  ${RED}❌${NC} Budget tokens"

echo ""

# ── Dernier projet ────────────────────────────────────────────────────────────
echo -e "${BOLD}Dernier projet${NC}"
if [ -f "$ORCH_DIR/.last-project" ]; then
    local_last=$(cat "$ORCH_DIR/.last-project")
    if [ -d "$local_last" ]; then
        echo -e "  ${CYAN}→${NC} $local_last"
    else
        echo -e "  ${YELLOW}⚠️${NC} $local_last (dossier introuvable)"
    fi
else
    echo -e "  ${YELLOW}—${NC} Aucun projet lancé"
fi

echo ""
echo -e "${BOLD}──────────────────────────────────────${NC}"
echo -e "Lancer : ${CYAN}./launch.sh${NC}"
