# React + Vite

# .gitignore
.env
/node_modules

## Schéma partenaires/coupons

Un schéma SQL a été ajouté dans `database_schema_partenaires.sql` pour couvrir ce besoin:

- table globale `partenaires` avec:
  - `partner_name`
  - `logo_url`
  - `steps` (JSONB, étapes du partenaire)
- table dédiée par partenaire: `coupons_<partner_slug>`
- création automatique de la table dédiée via trigger à l'insertion d'un partenaire.

Exemple de noms de tables générées:
- `coupons_carrefour`
- `coupons_lidl`
