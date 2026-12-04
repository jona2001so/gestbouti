#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════════════════════
# Gest-Boutique — Installation VPS de secours (swap, verrous, services)
# À exécuter en root dans le dossier deploy/ :  bash setup_vps.sh
# ═══════════════════════════════════════════════════════════════════════
set -euo pipefail
cd "$(dirname "$0")"

log() { echo -e "\e[1;32m[SETUP]\e[0m $*"; }

# ─────────────────────────────────────────────────────────────────────
# 1) SWAP 4 Go + swappiness=10 (évite le crash quand la RAM sature)
# ─────────────────────────────────────────────────────────────────────
log "Configuration du swap (4 Go)…"
if [ ! -f /swapfile ]; then
  fallocate -l 4G /swapfile 2>/dev/null || dd if=/dev/zero of=/swapfile bs=1M count=4096 status=progress
  chmod 600 /swapfile
  mkswap /swapfile >/dev/null
  swapon /swapfile
  grep -q '/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
else
  swapon /swapfile 2>/dev/null || true
fi

# swappiness=10 : n'utilise le swap qu'en dernier recours
sed -i '/^vm.swappiness/d' /etc/sysctl.conf || true
echo 'vm.swappiness=10' >> /etc/sysctl.conf
sysctl -p >/dev/null 2>&1 || true
log "Swap actif : $(swapon --show=size --noheadings | tr -d ' ')"

# ─────────────────────────────────────────────────────────────────────
# 2) SCRIPTS (métriques locales + nettoyage verrous + sauvegarde)
# ─────────────────────────────────────────────────────────────────────
log "Installation des scripts…"
mkdir -p /opt/scripts /var/lib/gestboutique /var/backups/gestboutique /usr/local/bin

install -m 0755 scripts/vps_metrics.sh        /opt/scripts/vps_metrics.sh
install -m 0755 scripts/gest-clean-locks.sh   /usr/local/bin/gest-clean-locks.sh
install -m 0755 backup/gestboutique-backup.sh /usr/local/bin/gestboutique-backup.sh

# ─────────────────────────────────────────────────────────────────────
# 3) TÂCHE CRON : collecte des métriques toutes les 5 minutes
# ─────────────────────────────────────────────────────────────────────
log "Planification cron (métriques)…"
CRON_LINE="*/5 * * * * /opt/scripts/vps_metrics.sh >> /var/log/vps_metrics.log 2>&1"
( crontab -l 2>/dev/null | grep -v 'vps_metrics.sh' ; echo "$CRON_LINE" ) | crontab -

# ─────────────────────────────────────────────────────────────────────
# 4) BASE DE DONNÉES : config résiliente aux coupures
# ─────────────────────────────────────────────────────────────────────
if [ -f mysql/99-gestboutique.cnf ] && [ -d /etc/mysql/mariadb.conf.d ]; then
  log "Installation de la config MariaDB résiliente…"
  install -m 0644 mysql/99-gestboutique.cnf /etc/mysql/mariadb.conf.d/99-gestboutique.cnf
  systemctl restart mariadb || true
fi

# ─────────────────────────────────────────────────────────────────────
# 5) SERVICES SYSTEMD (backend auto-réparateur + sauvegarde)
# ─────────────────────────────────────────────────────────────────────
log "Installation des services systemd…"
install -m 0644 systemd/gest-backend.service /etc/systemd/system/gest-backend.service
if [ -f backup/gestboutique-backup.service ]; then
  install -m 0644 backup/gestboutique-backup.service /etc/systemd/system/gestboutique-backup.service
  install -m 0644 backup/gestboutique-backup.timer   /etc/systemd/system/gestboutique-backup.timer
fi

# Désactive l'ancien service éventuel (même port 8080) pour éviter le conflit
if systemctl list-unit-files | grep -q '^gestboutique.service'; then
  log "Désactivation de l'ancien service gestboutique.service…"
  systemctl disable --now gestboutique.service 2>/dev/null || true
fi

systemctl daemon-reload
systemctl enable --now gest-backend.service
systemctl enable --now gestboutique-backup.timer

log "Terminé."
echo "  • Backend        : systemctl status gest-backend.service"
echo "  • Sauvegarde     : systemctl list-timers gestboutique-backup.timer"
echo "  • Métriques JSON : cat /var/lib/gestboutique/vps_metrics.json"
echo "  • Swap           : swapon --show"
echo "⚠  Éditez /etc/systemd/system/gest-backend.service pour définir JWT_SECRET."
