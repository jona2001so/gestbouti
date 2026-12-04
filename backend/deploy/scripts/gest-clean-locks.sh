#!/usr/bin/env bash
# Gest-Boutique — nettoyage des verrous résiduels après une coupure brutale.
# Appelé en ExecStartPre par gest-backend.service.
set -u

# ── MySQL / MariaDB : pid + socket périmés si aucun serveur ne tourne ──
if ! pgrep -x mariadbd >/dev/null 2>&1 && ! pgrep -x mysqld >/dev/null 2>&1; then
  rm -f /run/mysqld/mysqld.pid /run/mysqld/mysqld.sock /var/run/mysqld/mysqld.pid /var/run/mysqld/mysqld.sock 2>/dev/null || true
fi
mkdir -p /run/mysqld
chown mysql:mysql /run/mysqld 2>/dev/null || true

# ── Verrous applicatifs éventuels ──
rm -f /app/*.lock /tmp/gestboutique*.lock 2>/dev/null || true

# ── Vérifie/rend (re)disponible le répertoire de travail ──
mkdir -p /app
exit 0
