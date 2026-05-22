---
name: create-agent
description: Crée un fichier agent dédié à une tâche précise, avec un prompt ciblé et des outils réduits au strict nécessaire
trigger: Quand le chef de projet veut créer un agent spécialisé pour une tâche spécifique (pas un rôle générique)
tools: Write, Read
---

# Skill : create-agent

## Quand l'utiliser

Utilise ce skill quand une tâche est :
- **Bien délimitée** : périmètre de fichiers connu à l'avance
- **Répétitive ou coûteuse** : plusieurs agents vont faire la même exploration → précarge le contexte
- **Ultra-spécialisée** : un agent générique passerait des tokens à comprendre ce qui n'est pas son job

## Ce que ça apporte

| Générique | Tâche-spécifique |
|-----------|-----------------|
| Explore le projet au démarrage | Contexte déjà chargé dans le prompt |
| Tous les outils disponibles | Uniquement les outils nécessaires |
| Prompt généraliste (~2K tokens) | Prompt ciblé (~500 tokens) |
| Risque de déviation hors scope | Scope dur-codé dans le prompt |

## Procédure

### 1. Collecte des infos

Réponds à ces questions avant de créer l'agent :

- **Nom** : verbe-noun court en kebab-case (ex: `migrate-auth`, `fix-pagination`, `seed-db`)
- **Objectif** : 1 phrase précise ("Migrer le modèle User de MongoDB vers PostgreSQL")
- **Fichiers concernés** : liste exacte des fichiers à lire/modifier
- **Outils nécessaires** : sous-ensemble de `Bash, Read, Write, Edit, Glob, Grep`
  - Analyse seule → `Read, Grep, Glob`
  - Modifications simples → `Read, Edit`
  - Création de fichiers → `Read, Write`
  - Tout → `Bash, Read, Write, Edit`
- **Contraintes spécifiques** : frameworks, conventions, choses à NE PAS toucher
- **Critère de succès** : comment savoir que c'est terminé

### 2. Format du fichier agent

Crée le fichier dans `.claude/agents/{nom}.md` du projet cible :

```markdown
---
name: {nom}
description: {description courte — sera utilisée par Claude pour choisir l'agent}
tools: {liste d'outils séparés par virgule}
---

# Agent : {Nom lisible}

## Contexte pré-chargé

**Projet** : {nom du projet}
**Stack** : {technologies utilisées}
**Fichiers concernés** :
- `{chemin/vers/fichier1}` — {rôle}
- `{chemin/vers/fichier2}` — {rôle}

**Ce que tu dois savoir** :
- {info contexte 1 — évite à l'agent de devoir l'explorer}
- {info contexte 2}
- {conventions spécifiques à respecter}

## Ta mission

{Description précise de la tâche en 2-4 phrases}

## Périmètre strict

✅ Tu touches UNIQUEMENT :
- {fichier ou dossier autorisé}

❌ Tu ne touches PAS :
- {ce qui est hors scope}
- {ce qui est géré par un autre agent}

## Étapes

1. {Première action concrète}
2. {Deuxième action}
3. ...

## Quand tu as terminé

- Envoie un message au team-lead avec : fichiers modifiés + résultat + problèmes éventuels
- Ne fais RIEN d'autre une fois ta mission accomplie
```

### 3. Règles de nommage des outils

| Besoin | Outils |
|--------|--------|
| Lecture seule (analyse, audit) | `Read, Grep, Glob` |
| Lecture + édition ciblée | `Read, Edit` |
| Lecture + création fichiers | `Read, Write` |
| Scripts shell nécessaires | Ajoute `Bash` |
| Tout accès | `Bash, Read, Write, Edit, Glob, Grep` |

**Règle d'or** : moins d'outils = moins de tokens = moins de risque de déviation.

### 4. Exemple concret

Tâche : "Ajouter la pagination au composant ProductList"

```markdown
---
name: add-pagination-productlist
description: Ajoute la pagination au composant ProductList dans src/components/ProductList.tsx
tools: Read, Edit
---

# Agent : Pagination ProductList

## Contexte pré-chargé

**Projet** : e-commerce-app
**Stack** : React 18 + TypeScript + Tailwind
**Fichiers concernés** :
- `src/components/ProductList.tsx` — composant à modifier
- `src/hooks/useProducts.ts` — hook existant qui gère le fetch (supporte déjà `page` et `limit`)
- `src/types/product.ts` — types Product et PaginationMeta déjà définis

**Ce que tu dois savoir** :
- Le hook `useProducts(page, limit)` retourne `{ data, total, isLoading }`
- Le design system est dans `design/design-system.json` — utilise les tokens spacing/color
- Le composant actuel affiche TOUS les produits sans pagination
- Taille de page standard du projet : 20 items

## Ta mission

Modifier `ProductList.tsx` pour afficher les produits page par page avec des boutons Précédent/Suivant. Utilise le hook `useProducts` existant — ne créé pas de nouvelle logique de fetch.

## Périmètre strict

✅ Tu touches UNIQUEMENT :
- `src/components/ProductList.tsx`

❌ Tu ne touches PAS :
- `useProducts.ts` (déjà compatible pagination)
- Les autres composants
- Les fichiers de types

## Étapes

1. Lis `ProductList.tsx` pour comprendre la structure actuelle
2. Lis `useProducts.ts` pour vérifier l'API exacte du hook
3. Ajoute un state `currentPage` (useState)
4. Remplace le fetch actuel par `useProducts(currentPage, 20)`
5. Ajoute les boutons Précédent/Suivant avec désactivation aux limites
6. Teste mentalement les edge cases (page 1, dernière page, 0 résultats)

## Quand tu as terminé

Message au team-lead avec :
- ✅ `ProductList.tsx` modifié
- Résumé des changements (state ajouté, logique pagination)
- Problèmes éventuels (si le design system manque des tokens)
```

## Quand NE PAS créer un agent tâche-spécifique

- La tâche couvre tout le projet → agent générique (frontend-dev, backend-dev)
- La tâche est < 5 min de travail → fais-le directement
- Le scope n'est pas encore clair → clarifie d'abord, crée ensuite
