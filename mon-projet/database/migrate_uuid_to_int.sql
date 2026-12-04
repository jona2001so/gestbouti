-- ============================================================
-- Migration : UUID → IDs entiers par boutique
-- Fichier : backend/database/migrate_uuid_to_int.sql
-- Usage   : mysql -u root gestboutique < migrate_uuid_to_int.sql
-- ============================================================
-- Prérequis : mysqldump gestboutique > backup_avant_migration.sql
-- ============================================================

-- ── Désactiver les contraintes FK ──────────────────────────
SET FOREIGN_KEY_CHECKS = 0;

-- ═══════════════════════════════════════════════════════════
-- PHASE 1 : Dé-doublonnage des produits
-- (même store_id + name + price + cost_price → garder le plus ancien)
-- ═══════════════════════════════════════════════════════════

-- Table temporaire des IDs à supprimer
DROP TEMPORARY TABLE IF EXISTS prod_dupes;
CREATE TEMPORARY TABLE prod_dupes (id VARCHAR(36) PRIMARY KEY);

INSERT INTO prod_dupes (id)
SELECT p1.id
FROM products p1
INNER JOIN (
  SELECT store_id, name, price, cost_price, MIN(created_at) AS min_created
  FROM products
  GROUP BY store_id, name, price, cost_price
  HAVING COUNT(*) > 1
) dup ON  p1.store_id    = dup.store_id
       AND p1.name        = dup.name
       AND p1.price       = dup.price
       AND p1.cost_price  = dup.cost_price
       AND p1.created_at != dup.min_created;

-- Ré-assigner les références avant suppression
UPDATE stock_movements sm
  INNER JOIN prod_dupes d ON sm.product_id = d.id
  INNER JOIN products   p ON p.store_id = sm.store_id
                          AND p.name = (SELECT name FROM products WHERE id = d.id LIMIT 1)
  SET sm.product_id = p.id
  WHERE p.id NOT IN (SELECT id FROM prod_dupes);

UPDATE order_items oi
  INNER JOIN prod_dupes d ON oi.product_id = d.id
  INNER JOIN products   p ON p.store_id = oi.store_id
                          AND p.name = (SELECT name FROM products WHERE id = d.id LIMIT 1)
  SET oi.product_id = p.id
  WHERE p.id NOT IN (SELECT id FROM prod_dupes);

DELETE oi FROM order_items oi
  INNER JOIN prod_dupes d ON oi.product_id = d.id;

DELETE sm FROM stock_movements sm
  INNER JOIN prod_dupes d ON sm.product_id = d.id;

DELETE p FROM products p
  INNER JOIN prod_dupes d ON p.id = d.id;

DROP TEMPORARY TABLE prod_dupes;

-- ═══════════════════════════════════════════════════════════
-- PHASE 2 : Création des mappings (old UUID → new integer)
-- Les IDs sont stockés en VARCHAR comme les originaux
-- ═══════════════════════════════════════════════════════════

DROP TEMPORARY TABLE IF EXISTS cat_map;
CREATE TEMPORARY TABLE cat_map (
  old_id VARCHAR(36) PRIMARY KEY,
  new_id VARCHAR(36) NOT NULL,
  store_id VARCHAR(36) NOT NULL
);
INSERT INTO cat_map (old_id, new_id, store_id)
SELECT id,
       CAST(ROW_NUMBER() OVER (PARTITION BY store_id ORDER BY created_at, id) AS CHAR),
       store_id
FROM categories;

DROP TEMPORARY TABLE IF EXISTS cli_map;
CREATE TEMPORARY TABLE cli_map (
  old_id VARCHAR(36) PRIMARY KEY,
  new_id VARCHAR(36) NOT NULL,
  store_id VARCHAR(36) NOT NULL
);
INSERT INTO cli_map (old_id, new_id, store_id)
SELECT id,
       CAST(ROW_NUMBER() OVER (PARTITION BY store_id ORDER BY created_at, id) AS CHAR),
       store_id
FROM clients;

DROP TEMPORARY TABLE IF EXISTS prod_map;
CREATE TEMPORARY TABLE prod_map (
  old_id VARCHAR(36) PRIMARY KEY,
  new_id VARCHAR(36) NOT NULL,
  store_id VARCHAR(36) NOT NULL
);
INSERT INTO prod_map (old_id, new_id, store_id)
SELECT id,
       CAST(ROW_NUMBER() OVER (PARTITION BY store_id ORDER BY created_at, id) AS CHAR),
       store_id
FROM products;

DROP TEMPORARY TABLE IF EXISTS ord_map;
CREATE TEMPORARY TABLE ord_map (
  old_id VARCHAR(36) PRIMARY KEY,
  new_id VARCHAR(36) NOT NULL,
  store_id VARCHAR(36) NOT NULL
);
INSERT INTO ord_map (old_id, new_id, store_id)
SELECT id,
       CAST(ROW_NUMBER() OVER (PARTITION BY store_id ORDER BY created_at, id) AS CHAR),
       store_id
FROM orders;

DROP TEMPORARY TABLE IF EXISTS oi_map;
CREATE TEMPORARY TABLE oi_map (
  old_id VARCHAR(36) PRIMARY KEY,
  new_id VARCHAR(36) NOT NULL,
  store_id VARCHAR(36) NOT NULL
);
INSERT INTO oi_map (old_id, new_id, store_id)
SELECT id,
       CAST(ROW_NUMBER() OVER (PARTITION BY store_id ORDER BY created_at, id) AS CHAR),
       store_id
FROM order_items;

DROP TEMPORARY TABLE IF EXISTS sm_map;
CREATE TEMPORARY TABLE sm_map (
  old_id VARCHAR(36) PRIMARY KEY,
  new_id VARCHAR(36) NOT NULL,
  store_id VARCHAR(36) NOT NULL
);
INSERT INTO sm_map (old_id, new_id, store_id)
SELECT id,
       CAST(ROW_NUMBER() OVER (PARTITION BY store_id ORDER BY created_at, id) AS CHAR),
       store_id
FROM stock_movements;

-- ═══════════════════════════════════════════════════════════
-- PHASE 3 : Mettre à jour les références (FK → nouveaux IDs)
-- ═══════════════════════════════════════════════════════════

-- products.category_id → cat_map.new_id
UPDATE products p
  INNER JOIN cat_map m ON p.category_id = m.old_id
  SET p.category_id = m.new_id
  WHERE p.category_id IS NOT NULL AND p.category_id != '';

-- order_items.order_id → ord_map.new_id
UPDATE order_items oi
  INNER JOIN ord_map m ON oi.order_id = m.old_id
  SET oi.order_id = m.new_id;

-- order_items.product_id → prod_map.new_id
UPDATE order_items oi
  INNER JOIN prod_map m ON oi.product_id = m.old_id
  SET oi.product_id = m.new_id;

-- stock_movements.product_id → prod_map.new_id
UPDATE stock_movements sm
  INNER JOIN prod_map m ON sm.product_id = m.old_id
  SET sm.product_id = m.new_id;

-- payment_records.order_id → ord_map.new_id
UPDATE payment_records pr
  INNER JOIN ord_map m ON pr.order_id = m.old_id
  SET pr.order_id = m.new_id
  WHERE pr.order_id IS NOT NULL AND pr.order_id != '';

-- ═══════════════════════════════════════════════════════════
-- PHASE 4 : Mettre à jour les PKs (les id principaux)
-- ═══════════════════════════════════════════════════════════

UPDATE categories c
  INNER JOIN cat_map m ON c.id = m.old_id
  SET c.id = m.new_id;

UPDATE clients cl
  INNER JOIN cli_map m ON cl.id = m.old_id
  SET cl.id = m.new_id;

UPDATE products pr
  INNER JOIN prod_map m ON pr.id = m.old_id
  SET pr.id = m.new_id;

UPDATE orders o
  INNER JOIN ord_map m ON o.id = m.old_id
  SET o.id = m.new_id;

UPDATE order_items oi
  INNER JOIN oi_map m ON oi.id = m.old_id
  SET oi.id = m.new_id;

UPDATE stock_movements sm
  INNER JOIN sm_map m ON sm.id = m.old_id
  SET sm.id = m.new_id;

-- ═══════════════════════════════════════════════════════════
-- PHASE 5 : Nettoyage
-- ═══════════════════════════════════════════════════════════

DROP TEMPORARY TABLE IF EXISTS cat_map;
DROP TEMPORARY TABLE IF EXISTS cli_map;
DROP TEMPORARY TABLE IF EXISTS prod_map;
DROP TEMPORARY TABLE IF EXISTS ord_map;
DROP TEMPORARY TABLE IF EXISTS oi_map;
DROP TEMPORARY TABLE IF EXISTS sm_map;

-- ── Réactiver les contraintes FK ──────────────────────────
SET FOREIGN_KEY_CHECKS = 1;

-- ═══════════════════════════════════════════════════════════
-- VÉRIFICATION RAPIDE
-- ═══════════════════════════════════════════════════════════

SELECT 'categories' AS tbl, COUNT(*) AS total, SUM(CASE WHEN id REGEXP '^[0-9]+$' THEN 1 ELSE 0 END) AS ints, SUM(CASE WHEN id NOT REGEXP '^[0-9]+$' THEN 1 ELSE 0 END) AS uuids FROM categories
UNION ALL
SELECT 'clients',    COUNT(*), SUM(CASE WHEN id REGEXP '^[0-9]+$' THEN 1 ELSE 0 END), SUM(CASE WHEN id NOT REGEXP '^[0-9]+$' THEN 1 ELSE 0 END) FROM clients
UNION ALL
SELECT 'products',   COUNT(*), SUM(CASE WHEN id REGEXP '^[0-9]+$' THEN 1 ELSE 0 END), SUM(CASE WHEN id NOT REGEXP '^[0-9]+$' THEN 1 ELSE 0 END) FROM products
UNION ALL
SELECT 'orders',     COUNT(*), SUM(CASE WHEN id REGEXP '^[0-9]+$' THEN 1 ELSE 0 END), SUM(CASE WHEN id NOT REGEXP '^[0-9]+$' THEN 1 ELSE 0 END) FROM orders
UNION ALL
SELECT 'order_items',COUNT(*), SUM(CASE WHEN id REGEXP '^[0-9]+$' THEN 1 ELSE 0 END), SUM(CASE WHEN id NOT REGEXP '^[0-9]+$' THEN 1 ELSE 0 END) FROM order_items
UNION ALL
SELECT 'stock_movements', COUNT(*), SUM(CASE WHEN id REGEXP '^[0-9]+$' THEN 1 ELSE 0 END), SUM(CASE WHEN id NOT REGEXP '^[0-9]+$' THEN 1 ELSE 0 END) FROM stock_movements;
