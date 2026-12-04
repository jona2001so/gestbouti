-- ============================================================
-- Migration complémentaire : payment_records.id → entier
-- Fichier : backend/database/migrate_payment_records_int.sql
-- Usage   : mysql -u root gestboutique < migrate_payment_records_int.sql
-- ============================================================
-- À exécuter APRÈS migrate_uuid_to_int.sql.
-- La table payment_records a été laissée en UUID lors de la
-- migration principale (seul order_id a été converti). On aligne
-- son id sur le même format (entier stocké en VARCHAR) que les
-- autres tables (products, orders, ...) pour permettre le sync.
-- ============================================================

-- ── Désactiver les contraintes FK ──────────────────────────
SET FOREIGN_KEY_CHECKS = 0;

-- ═══════════════════════════════════════════════════════════
-- PHASE 1 : Mapping anciens UUID → nouveaux entiers
-- ═══════════════════════════════════════════════════════════

DROP TEMPORARY TABLE IF EXISTS pay_map;
CREATE TEMPORARY TABLE pay_map (
  old_id VARCHAR(36) PRIMARY KEY,
  new_id VARCHAR(36) NOT NULL
);
INSERT INTO pay_map (old_id, new_id)
SELECT id,
       CAST(ROW_NUMBER() OVER (ORDER BY created_at, id) AS CHAR)
FROM payment_records;

-- ═══════════════════════════════════════════════════════════
-- PHASE 2 : Réécrire les ids
-- ═══════════════════════════════════════════════════════════

UPDATE payment_records pr
  INNER JOIN pay_map m ON pr.id = m.old_id
  SET pr.id = m.new_id;

DROP TEMPORARY TABLE IF EXISTS pay_map;

-- ═══════════════════════════════════════════════════════════
-- PHASE 3 : Ajouter la colonne updated_at (requise par CreateItem)
-- ═══════════════════════════════════════════════════════════

ALTER TABLE payment_records
  ADD COLUMN IF NOT EXISTS updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP;

-- ═══════════════════════════════════════════════════════════
-- PHASE 4 : Réinitialiser l'auto-incrément
-- (basé sur le plus grand id existant)
-- ═══════════════════════════════════════════════════════════

SET @max_id = (SELECT COALESCE(MAX(CAST(id AS UNSIGNED)), 0) + 1 FROM payment_records);
SET @sql = CONCAT('ALTER TABLE payment_records AUTO_INCREMENT = ', @max_id);
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- ── Réactiver les contraintes FK ──────────────────────────
SET FOREIGN_KEY_CHECKS = 1;

-- ═══════════════════════════════════════════════════════════
-- VÉRIFICATION RAPIDE
-- ═══════════════════════════════════════════════════════════

SELECT 'payment_records' AS tbl, COUNT(*) AS total, SUM(CASE WHEN id REGEXP '^[0-9]+$' THEN 1 ELSE 0 END) AS ints, SUM(CASE WHEN id NOT REGEXP '^[0-9]+$' THEN 1 ELSE 0 END) AS uuids FROM payment_records;