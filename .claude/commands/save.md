---
allowed-tools: Bash(git *), Bash(ls *), Bash(grep *), Bash(find *), Read, Write, Edit, Glob, Grep
description: Sauvegarde session (résumé) + commit + push tout le projet
argument-hint: [message-optionnel]
---

## Contexte
- Branche : !`git rev-parse --abbrev-ref HEAD`
- Status : !`git status --short`
- Dernier _raw : !`ls -t sessions/_raw/*.md 2>/dev/null | head -1`
- Derniers commits : !`git log --oneline -5`

## Tâche

### 1. Générer le résumé de session
- Trouver le `sessions/_raw/*.md` le plus récent (ordre lexicographique = chronologique vu le format YYYY-MM-DD_HHMM)
- Si présent : lire son contenu, noter le timestamp exact dans le nom du fichier
- Si absent (cas-limite) : générer depuis le contexte courant avec timestamp = maintenant (`date '+%Y-%m-%d_%H%M'`)
- Écrire `sessions/YYYY-MM-DD_HHMM.md` (MÊME timestamp que le _raw quand présent) selon ce template EXACT (8 sections) :

```markdown
# Session YYYY-MM-DD HH:MM

## Contexte
Bref rappel de l'état du projet en début de session.

## Objectifs de la session
- ...

## Ce qui a été fait
- ...

## Décisions prises
- ...

## Livrables
- ...

## Problèmes rencontrés
- ...

## Prochaines étapes
- [ ] ...

## Notes
Texte libre.
```

- Si décision permanente → mettre à jour `MEMORY.md` (table `## Permanent decisions`)
- Si décision FORMELLE → ajouter une ligne au tableau de `context/decisions.md`

### 2. Garde-fou secrets (OBLIGATOIRE avant commit)
Lister les fichiers qui seraient stagés par `git add -A` :
`git status --porcelain | awk '{print $2}'`

Grep contre les patterns suspects (case-insensitive) :
`\.env$|\.env\.|\.key$|\.pem$|\.p12$|credentials|secrets?/|id_rsa|\.ppk$|\.pfx$`

Si match :
- AFFICHER la liste à l'utilisateur dans le résumé console
- DEMANDER confirmation explicite avant de continuer (l'agent qui exécute la commande doit s'arrêter et demander)
- NE PAS commit tant que l'utilisateur n'a pas dit OK

Si aucun match : continuer directement.

### 3. Commit + push
- `git add -A`
- Message conventionnel :
  - Si `$ARGUMENTS` non vide : `session(YYYY-MM-DD): $ARGUMENTS`
  - Sinon : `session(YYYY-MM-DD): auto-save HH:MM` (résumé court généré depuis ce qui a été fait)
- `git commit -m "..."`
- Si remote configuré : `GIT_TERMINAL_PROMPT=0 git push` ; logger erreur explicite si rc != 0
- Sinon : skip push avec message info

### 4. Confirmation finale
Afficher à l'utilisateur :
- SHA du commit (`git rev-parse --short HEAD`)
- Branche
- Statut push (success / no remote / failed avec raison)
- Chemin du résumé de session écrit

## Règles
- Reste concis dans le résumé : but = retrouver vite le contexte
- Ne JAMAIS modifier une session passée (corriger via une nouvelle)
- Préfère enrichir MEMORY.md plutôt que dupliquer dans chaque session
- L'encodage doit être UTF-8 SANS BOM
