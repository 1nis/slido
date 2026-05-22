---
name: project-analysis
description: Analyse complète d'un projet existant — structure, stack, conventions, dette technique
trigger: Quand un projet existant est ouvert, quand l'utilisateur dit "analyse", "audit", "regarde le projet"
tools: Bash, Read
---

# Skill : Analyse de Projet Existant

## Utilisation

Invoqué automatiquement en Phase 0 quand le dossier de travail contient du code.

## Procédure d'analyse

### 1. Structure du projet
```bash
rtk find . -maxdepth 3 -type f \
  -not -path '*/node_modules/*' \
  -not -path '*/.git/*' \
  -not -path '*/dist/*' \
  -not -path '*/.next/*' \
  -not -path '*/target/*' \
  -not -path '*/__pycache__/*' \
  | head -80
```

### 2. Stack technique
Lis ces fichiers s'ils existent :
- `package.json` → name, scripts, dependencies, devDependencies
- `tsconfig.json` → strictness, paths, target
- Config framework (next.config, vite.config, nuxt.config, etc.)
- `Dockerfile` / `docker-compose.yml`
- `.github/workflows/` → CI/CD

### 3. Conventions de code
Cherche et lis :
- `.eslintrc*` / `eslint.config.*` → règles de linting
- `.prettierrc*` → formatting
- `.editorconfig`
- `CLAUDE.md` existant → instructions IA
- `.cursorrules` / `.windsurfrules` → instructions pour d'autres AI
- `CONTRIBUTING.md` → guidelines du projet

### 4. Tests existants
```bash
rtk find . -name "*.test.*" -o -name "*.spec.*" -o -name "__tests__" | head -20
```
Identifie : framework, couverture approximative, patterns de test.

### 5. Git history (si dispo)
```bash
rtk git log --oneline -20 2>/dev/null || true
rtk git branch -a 2>/dev/null | head -10 || true
```

### 6. Design existant
Cherche :
- `design/` / `styles/` / `theme/`
- Variables CSS (`--color`, `--font`, `--spacing`)
- Config Tailwind custom
- Fichiers de tokens (JSON, YAML)

### 7. Configurations Claude/IA existantes
```bash
ls -la .claude/ 2>/dev/null || true
ls -la .claude/agents/ 2>/dev/null || true
ls -la .claude/skills/ 2>/dev/null || true
```
Si des agents ou skills custom existent → les lister et les intégrer au plan.

### 8. Points de vigilance
Cherche :
```bash
# TODOs et FIXMEs
rtk grep -rn "TODO\|FIXME\|HACK\|XXX\|DEPRECATED" --include="*.ts" --include="*.js" --include="*.py" . 2>/dev/null | head -20

# Secrets potentiels (ne jamais les afficher en entier !)
rtk grep -rn "password\|secret\|api.key\|API_KEY" --include="*.ts" --include="*.js" --include="*.env*" . 2>/dev/null | wc -l
```

## Rapport

```
📊 ANALYSE DU PROJET EXISTANT
══════════════════════════════

📁 Structure
  - Type : [monorepo / app classique / lib / fullstack / etc.]
  - Dossiers principaux : [src/, app/, api/, etc.]
  - Fichiers : [N fichiers hors deps]

⚙️ Stack Technique
  - Runtime    : [Node 20 / Python 3.12 / etc.]
  - Framework  : [Next.js 14 / Nuxt 3 / FastAPI / etc.]
  - Langage    : [TypeScript strict / JavaScript / etc.]
  - Styling    : [Tailwind / CSS Modules / Styled Components / etc.]
  - Tests      : [Vitest / Jest / Playwright / aucun]
  - CI/CD      : [GitHub Actions / aucun]

📦 Dépendances
  - Production  : [N packages]
  - Dev         : [N packages]
  - À jour      : [Oui/Non/Partiellement]

🎨 Design System
  - Présent : [Oui/Non]
  - Type    : [Tokens JSON / Config Tailwind / CSS vars / etc.]

🤖 Configurations IA existantes
  - CLAUDE.md    : [Oui/Non — résumé si oui]
  - Agents       : [liste]
  - Skills       : [liste]
  - Autres (.cursorrules, etc.) : [liste]

📝 Conventions détectées
  - Nommage : [camelCase / kebab-case / etc.]
  - Structure : [atomic design / feature-based / etc.]
  - Linting : [ESLint config trouvée — règles clés]

⚠️ Points d'attention
  - [TODOs/FIXMEs trouvés : N]
  - [Secrets potentiels : N occurrences à vérifier]
  - [Dette technique visible : ...]

💡 Observations
  - [Forces du projet]
  - [Faiblesses identifiées]
  - [Ce qui est bien structuré vs ce qui est chaotique]
```
