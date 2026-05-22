---
name: design-review
description: Analyse et valide un fichier design-system.json pour s'assurer qu'il est complet et cohérent
trigger: Quand un fichier design-system.json est présent ou quand l'utilisateur parle de DA/design
tools: Read
---

# Skill : Design Review

## Utilisation

Invoqué quand un fichier `design/design-system.json` est détecté ou quand on parle de design.

## Checklist de validation

### Couleurs
- [ ] Palette primaire (5+ nuances)
- [ ] Palette secondaire
- [ ] Sémantiques (success, warning, error, info)
- [ ] Neutres (5+ nuances)
- [ ] Background, surface, overlay
- [ ] Texte (primary, secondary, disabled)

### Typographie
- [ ] Font family + fallback
- [ ] Échelle (xs → 4xl minimum)
- [ ] Line heights, font weights

### Spacing
- [ ] Échelle (8+ valeurs)
- [ ] Unité de base (4px ou 8px)

### Composants
- [ ] Boutons (variants + sizes)
- [ ] Inputs (états)
- [ ] Border radius, ombres

### Layout
- [ ] Breakpoints (mobile, tablet, desktop)
- [ ] Container max-widths

### Accessibilité
- [ ] Contraste ≥ 4.5:1
- [ ] Focus ring défini
- [ ] Taille min ≥ 14px

## Si des éléments manquent
Propose des valeurs par défaut. Attends validation avant de modifier.
