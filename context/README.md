# Context — règles d'économie de tokens

> **⚠️ Avertissement sécurité**
> Ce dossier est auto-commit + push par le Stop hook. **NE JAMAIS** y placer :
> - Fichiers `.env` ou autres secrets
> - Tokens, clés API, credentials
> - Données personnelles
>
> Si tu dois conserver des credentials, mets-les ailleurs (gestionnaire de secrets, hors git).


Le dossier `context/` contient les fichiers thématiques détaillés référencés depuis MEMORY.md.

## Règles
- **Tables** pour faits denses (décisions, IDs, sprint).
- **Une session = un fichier**, jamais re-lire les anciennes — seul le dernier `sessions/*.md` compte.
- Quand une section de `MEMORY.md` dépasse ~50 lignes → la déplacer dans `context/<topic>.md`.
- **Sprint-based** : sprint actif en haut, anciens sprints dans `context/archive-sprintN.md`.
- Listes de prochaines étapes en `- [ ]` / `- [x]` uniquement.
- **Raw vs riche** : `sessions/_raw/` = bash brut (gratuit). `sessions/` = narration curée (1 fois au /save, jamais re-lue).
