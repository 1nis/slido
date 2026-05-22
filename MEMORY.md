# MEMORY — slido-quiz-bot-patched

Mémoire long terme. Relue par chef-de-projet en Phase -1 PRELOAD à chaque session.

## Project
Bot Python (Playwright + Gemini) qui répond automatiquement aux quiz/polls Slido. Fork patché de `Toroi01/slido-quiz-bot`. Usage cadré : défi humains-vs-IA **annoncé** (pas de triche en douce).

## Stack
Python 3.10+, Poetry, Playwright, google-generativeai, rich, python-dotenv. Tests : pytest. Qualité : ruff.

## Goals
- Bot fiable lançable en local (sans Docker)
- Usage transparent : faire jouer une IA contre des humains sur un Slido, en l'annonçant

## Permanent decisions
| Date | Decision | Justification |
|------|----------|---------------|
| 2026-05-21 | Usage transparent uniquement (défi humains-vs-IA annoncé) | Pas de triche en douce ; aucun mode furtivité ni erreurs volontaires |
| 2026-05-21 | Run Python local, pas de Docker | Choix utilisateur ; durcissement Docker hors périmètre |
| 2026-05-22 | `--handicap` = délai depuis l'apparition de la question + plancher 1s | Handicap lisible ; Slido bugue si réponse à 0s |
| 2026-05-22 | Dépôt git publié sur github.com/1nis/slido | Versioning + portfolio |

## Conventions
- Langue de travail: fr
- Sauvegarde session: `/save`
- Sessions dans `sessions/YYYY-MM-DD_HHMM.md` ; logs bruts dans `sessions/_raw/`
- Ne jamais éditer une session passée — corriger via une nouvelle
- Décisions formelles → `context/decisions.md`
- Commandes Bash préfixées `rtk`

## Active sprint
- [x] Audit qualité + sécurité, 11 corrections appliquées
- [x] Timer de réponse depuis l'apparition de la question
- [x] Dépôt git initialisé et publié

## Backlog / parking
- [ ] Décalage 0,3s du timer (`time.sleep(0.3)` tick→submit non compté dans `--handicap`)
- [ ] Migrer le SDK `google-generativeai` (déprécié) → `google.genai`
- [ ] Tester le bot sur un Slido test personnel
