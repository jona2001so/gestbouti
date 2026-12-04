#!/usr/bin/env bash
# Sauvegarde quotidienne de la base Gest-Boutique (robuste, sans verrou long).
set -euo pipefail

DIR="/var/backups/gestboutique"
DB="${DB_NAME:-gestboutique}"
USER="${DB_USER:-root}"
PASS="${DB_PASSWORD:-}"
STAMP="$(date +%Y%m%d-%H%M%S)"
mkdir -p "$DIR"

MYSQL_PWD="$PASS" mysqldump \
  --single-transaction \
  --quick \
  --routines \
  --events \
  --default-character-set=utf8mb4 \
  -u "$USER" "$DB" | gzip > "$DIR/${DB}-${STAMP}.sql.gz"

# Ne conserver que les 14 dernières sauvegardes
ls -1t "$DIR"/${DB}-*.sql.gz | tail -n +15 | xargs -r rm -f

echo "Sauvegarde effectuée : $DIR/${DB}-${STAMP}.sql.gz"
