-- Déduplique les rapports (le sync créait un nouvel enregistrement à chaque push)
DELETE r1 FROM reports r1
JOIN reports r2
  ON r1.store_id = r2.store_id
 AND r1.report_key = r2.report_key
WHERE r1.report_key IS NOT NULL
  AND r1.updated_at < r2.updated_at;

-- Empêche de futurs doublons : CreateItem fait déjà un ON DUPLICATE KEY UPDATE,
-- il restait bloqué car aucun index unique ne couvrait (store_id, report_key).
ALTER TABLE reports
  ADD UNIQUE KEY uq_store_report_key (store_id, report_key);