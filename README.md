# Slido Quiz Bot — Fork patché

Fork de [Toroi01/slido-quiz-bot](https://github.com/Toroi01/slido-quiz-bot) avec mises à jour pour Slido 2025+ et nouveaux modes.

## Esprit du fork

Conçu pour un usage **transparent et ludique** : faire s'affronter une IA (Gemini) contre des humains sur un Slido entre potes. Pas pour gagner en douce. Mode démo et flag handicap inclus pour équilibrer.

## Changements vs upstream

- **Sélecteurs DOM mis à jour** pour Slido v85+ : `#poll-submit-button`, aria-label sur inputs, fallback MUI classes
- **Détection auto poll vs quiz** : marche aussi bien sur un Slido quiz enchaîné que sur des polls isolés activés un par un par le présentateur
- **Détection auto single vs multi-select** : checkbox vs radio
- **Schema Gemini dynamique** : plus de limite à 10 choix (l'ancien enum est remplacé par un schema JSON array borné par le nombre réel de choix)
- **Gemini 2.0 Flash** en modèle principal (avec fallback 1.5 Flash → 1.5 Pro)
- **Mode `--handicap N`** : délai *total* avant de répondre, compté depuis l'apparition de la question — voir détail ci-dessous
- **Mode `--demo`** : log détaillé de chaque question (texte, choix, type, sélection finale)
- **Mode `--no-headless`** : affiche le navigateur pour voir le bot agir en live

## Mode `--handicap` — délai depuis l'apparition de la question

Le flag `--handicap N` fixe le temps **total** entre l'apparition d'une question et
l'envoi de la réponse, et non un délai qui s'ajouterait par-dessus la réflexion de
Gemini. Concrètement :

- Le chrono démarre dès que la question apparaît à l'écran.
- Le temps d'extraction du DOM + de réflexion de Gemini est **déduit** du handicap.
  Exemple : `--handicap 8`, Gemini répond en 2s → le bot attend encore 6s avant de
  soumettre (total ≈ 8s).
- Si Gemini est lent (extraction + réflexion ≥ handicap), ou sans `--handicap` du
  tout, un **plancher anti-bug de 1s** s'applique : le bot ne répond jamais
  instantanément, car Slido peut ignorer une réponse soumise à 0s.

Le délai effectivement appliqué est donc `max(1s, handicap - temps_déjà_écoulé)`.

## Setup (run local, sans Docker)

```bash
# 1. Copier le modèle d'environnement et y mettre ta clé Gemini
cp .env.example .env
# puis éditer .env : GOOGLE_API_KEY=ta_clé_gemini

# 2. Installer les dépendances
poetry install

# 3. Installer le navigateur Playwright
poetry run playwright install chromium

# 4. Lancer le bot
poetry run slido-quiz-bot -u "https://app.sli.do/event/XXXX" -n "GeminiBot"
```

La clé `GOOGLE_API_KEY` est lue automatiquement depuis le fichier `.env` à la racine
(via `python-dotenv`). Tu n'as donc à la renseigner qu'une seule fois. À défaut, tu
peux toujours l'exporter dans ton shell : `export GOOGLE_API_KEY="ta_clé_gemini"`.

Le fichier `.env` est ignoré par git — ne le commit jamais.

## Usage

```bash
# Standard
poetry run slido-quiz-bot -u "https://app.sli.do/event/XXXX" -n "GeminiBot"

# Mode démo avec handicap 8s : pour la soirée entre potes
poetry run slido-quiz-bot -u "https://app.sli.do/event/XXXX" -n "GeminiBot" --handicap 8 --demo --no-headless

# Tests sur ton propre Slido avant le jour J
poetry run slido-quiz-bot -u "https://app.sli.do/event/TON_TEST" -n "TestBot" --demo --no-headless
```

## Format Slido supporté

| Format | Détection | Comportement |
|--------|-----------|--------------|
| Quiz enchaîné (avec counter) | Présence de `[data-testid="question-counter"]` | Boucle jusqu'à dernière question puis sortie |
| Polls isolés | Pas de counter | Boucle infinie jusqu'à Ctrl+C |

| Type de question | Détection | Comportement |
|------------------|-----------|--------------|
| Single-select | `input[type="radio"]` | Sélectionne 1 réponse |
| Multi-select | `input[type="checkbox"]` | Sélectionne toutes les bonnes réponses selon Gemini |

## Notes

- Si les sélecteurs cassent (Slido change son DOM), inspecter l'écran actif avec F12 et mettre à jour les constantes en haut de `slido_bot.py`.
- Le mode `--demo` est très utile pour debugger et pour expliquer ce que fait le bot aux gens autour de toi.
