-- Schéma PostgreSQL pour gérer des partenaires et leurs coupons.
--
-- Objectif demandé:
-- 1) Une table globale qui contient les partenaires (nom, logo, étapes)
-- 2) Une table dédiée de coupons pour chaque partenaire: coupons_<partner_slug>

BEGIN;

-- 1) Table globale des partenaires
CREATE TABLE IF NOT EXISTS partenaires (
  id            BIGSERIAL PRIMARY KEY,
  partner_slug  TEXT NOT NULL UNIQUE,
  partner_name  TEXT NOT NULL,
  logo_url      TEXT,
  steps         JSONB NOT NULL DEFAULT '[]'::jsonb,
  is_active     BOOLEAN NOT NULL DEFAULT TRUE,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT partenaire_slug_format CHECK (partner_slug ~ '^[a-z0-9_]+$')
);

CREATE INDEX IF NOT EXISTS idx_partenaires_active ON partenaires(is_active);

-- 2) Fonction utilitaire pour créer la table coupons d'un partenaire
--    Exemple: coupons_carrefour, coupons_lidl, coupons_amazon
CREATE OR REPLACE FUNCTION create_partner_coupon_table(p_slug TEXT)
RETURNS VOID AS $$
DECLARE
  table_name TEXT;
BEGIN
  IF p_slug !~ '^[a-z0-9_]+$' THEN
    RAISE EXCEPTION 'Slug partenaire invalide: %', p_slug;
  END IF;

  table_name := format('coupons_%s', p_slug);

  EXECUTE format(
    'CREATE TABLE IF NOT EXISTS %I (
      id             BIGSERIAL PRIMARY KEY,
      code           TEXT NOT NULL UNIQUE,
      title          TEXT NOT NULL,
      description    TEXT,
      discount_type  TEXT NOT NULL DEFAULT ''amount'' CHECK (discount_type IN (''amount'', ''percent'')),
      discount_value NUMERIC(12,2) NOT NULL DEFAULT 0,
      starts_at      TIMESTAMPTZ,
      expires_at     TIMESTAMPTZ,
      max_uses       INTEGER,
      used_count     INTEGER NOT NULL DEFAULT 0,
      is_active      BOOLEAN NOT NULL DEFAULT TRUE,
      created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      updated_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      CONSTRAINT chk_dates CHECK (expires_at IS NULL OR starts_at IS NULL OR expires_at >= starts_at),
      CONSTRAINT chk_usage CHECK (max_uses IS NULL OR used_count <= max_uses)
    )', table_name
  );

  EXECUTE format('CREATE INDEX IF NOT EXISTS %I ON %I(is_active)', 'idx_' || table_name || '_active', table_name);
  EXECUTE format('CREATE INDEX IF NOT EXISTS %I ON %I(expires_at)', 'idx_' || table_name || '_expires_at', table_name);
END;
$$ LANGUAGE plpgsql;

-- 3) Trigger: quand un partenaire est ajouté, sa table coupons_<slug> est créée automatiquement
CREATE OR REPLACE FUNCTION trg_create_partner_table()
RETURNS TRIGGER AS $$
BEGIN
  PERFORM create_partner_coupon_table(NEW.partner_slug);
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS after_insert_create_partner_coupon_table ON partenaires;
CREATE TRIGGER after_insert_create_partner_coupon_table
AFTER INSERT ON partenaires
FOR EACH ROW
EXECUTE FUNCTION trg_create_partner_table();

-- 4) Données d'exemple
INSERT INTO partenaires (partner_slug, partner_name, logo_url, steps)
VALUES
  (
    'carrefour',
    'Carrefour',
    'https://cdn.example.com/logos/carrefour.png',
    '["Créer un compte", "Choisir un coupon", "Valider en caisse"]'::jsonb
  ),
  (
    'lidl',
    'Lidl',
    'https://cdn.example.com/logos/lidl.png',
    '["Installer l''application", "Activer le coupon", "Scanner à la caisse"]'::jsonb
  )
ON CONFLICT (partner_slug) DO NOTHING;

-- Crée les tables coupons des partenaires déjà existants
DO $$
DECLARE
  rec RECORD;
BEGIN
  FOR rec IN SELECT partner_slug FROM partenaires LOOP
    PERFORM create_partner_coupon_table(rec.partner_slug);
  END LOOP;
END $$;

COMMIT;
