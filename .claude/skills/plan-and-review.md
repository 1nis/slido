---
name: plan-and-review
description: Procédure structurée pour planifier un projet et faire une review avant exécution
trigger: Quand l'utilisateur demande de planifier, organiser, ou structurer un projet
tools: Read, Write
---

# Skill : Plan & Review

## Utilisation

Invoqué quand le chef de projet entre en Phase 3 (découpage en tâches).

## Procédure

### Étape 1 : Inventaire

Lis tous les fichiers de contexte :
- `CLAUDE.md` (instructions)
- `design/design-system.json` (si existe)
- Fichiers `.md` dans `docs/`
- Structure de `src/` (si existant)
- Agents et skills custom du projet

### Étape 2 : Analyse des dépendances

```
Fondation (config, structure, design tokens)
    ↓
Composants de base (boutons, inputs, layout)
    ↓
Composants complexes (formulaires, listes, modales)
    ↓
Pages / Routes
    ↓
Intégration API
    ↓
QA / Tests
    ↓
Pentest sécurité
```

### Étape 3 : Estimation

- **S** (Small) : < 10 fichiers, logique simple, ~10K tokens
- **M** (Medium) : 10-25 fichiers, logique modérée, ~25K tokens
- **L** (Large) : 25-50 fichiers, logique complexe, ~50K tokens
- **XL** (Extra Large) : 50+ fichiers → DIVISER en sous-tâches

### Étape 4 : Parallélisation

Règles :
1. Deux tâches parallèles SI : pas les mêmes fichiers ET pas de dépendance mutuelle
2. Maximum 4 agents simultanés
3. Ordre type :
   - Phase A : Designer (tokens) ∥ Backend (API types)
   - Phase B : Frontend (composants) — attend tokens
   - Phase C : Intégrateur — attend frontend + backend
   - Phase D : QA + Pentester — attend tout

### Étape 5 : Présentation

```
╔══════════════════════════════════════╗
║         PLAN DE PROJET               ║
╠══════════════════════════════════════╣
║ Projet : [nom]                       ║
║ Type   : [nouveau / existant]        ║
║ Tâches : [N]                         ║
║ Agents : [N]                         ║
║ Estimation : [S/M/L/XL]             ║
╚══════════════════════════════════════╝

Phase A (parallèle) :
  ├── #1 : ... [Designer]
  └── #2 : ... [Backend]

Phase B (après A) :
  └── #3 : ... [Frontend]

Phase C (après B) :
  └── #4 : ... [Intégrateur]

Phase D (après C) :
  ├── #5 : ... [QA]
  └── #6 : ... [Pentester]

⚠️ Risques :
  - ...

✅ Prêt pour validation ?
```
