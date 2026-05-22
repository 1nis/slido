# AI Orchestrator

Ce projet est un kit d'orchestration d'agents IA via Claude Code Agent Teams.

## Lancement

Le launcher (`launch.ps1` / `launch.sh`) demarre Claude Code avec `--agent chef-de-projet`.
L'agent chef de projet orchestre automatiquement les agents specialises via Agent Teams (teammates persistants avec monitoring natif).

## Agents disponibles

Definis dans `.claude/agents/` :

| Agent | Specialite |
|-------|-----------|
| chef-de-projet | Orchestration, planification, delegation (agent principal) |
| frontend-dev | Composants UI, React, CSS, responsive |
| backend-dev | API, logique metier, base de donnees |
| designer | Design system, tokens CSS, accessibilite |
| integrateur | Assemblage, routing, state management |
| qa | Tests, validation, review de code |
| pentester | Securite, audit OWASP |
| git-commit | Commit conventionnel + push |

## Architecture

### Orchestration : Agent Teams
Le chef de projet cree une equipe via `TeamCreate`, spawne des teammates, et distribue les taches via `TaskCreate`. Le monitoring est natif : le dashboard lit directement `~/.claude/teams/` et `~/.claude/tasks/`.

### Monitoring : Dashboard
Le dashboard (`dashboard/dashboard.sh`) affiche l'etat des agents en temps reel.
- **Source principale** : Agent Teams state (`~/.claude/teams/`, `~/.claude/tasks/`)
- **Fallback** : Status files des hooks PostToolUse (`logs/agents/*.status`)

### Variable d'environnement requise
`CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1` (configuree dans `.claude/settings.json`)

## Conventions

- Prefixe les commandes Bash avec `rtk` quand RTK est installe
- Les outils natifs Claude Code (Read, Write, Edit, Glob, Grep) n'utilisent PAS `rtk`
- Chaque agent ne touche que ses fichiers assignes
- Le design system de reference est dans `design/design-system.json`

## Mémoire persistante

Le kit utilise un système de mémoire markdown per-projet :
- `MEMORY.md` — mémoire long terme, relue par chef-de-projet en Phase -1 PRELOAD
- `sessions/YYYY-MM-DD_HHMM.md` — résumé riche de chaque session (généré par `/save`)
- `sessions/_raw/YYYY-MM-DD_HHMM.md` — log brut bash auto (Stop hook, zero token)
- `context/{decisions,stack,README}.md` — contexte thématique, table des décisions formelles

### Sauvegarder une session
Tape `/save` (vraie slash command native, définie dans `.claude/commands/save.md`). Elle :
1. Génère le résumé riche depuis le dernier `sessions/_raw/`
2. Met à jour `MEMORY.md` et `context/decisions.md` si nécessaire
3. Détecte les fichiers sensibles (`.env`, clés, secrets) avant commit (garde-fou)
4. Commit ET push **tout le projet** (pas juste la mémoire) avec un message conventionnel
5. Confirme avec SHA + branche + statut push

Le Stop hook capture toujours le log brut dans `sessions/_raw/` à chaque fin de tour, mais ne commit plus automatiquement.

### Règles d'économie de tokens
- Tables pour faits denses
- Une session = un fichier, jamais re-lue
- `MEMORY.md` reste lean (>50 lignes par section → splitter dans `context/`)
- Détails dans `context/README.md`
