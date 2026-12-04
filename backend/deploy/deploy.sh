#!/usr/bin/env bash
# Déploiement Gest-Boutique sur le VPS
set -euo pipefail
cd "$(dirname "$0")/.."

echo "==> Préparation de l'environnement"
if [ ! -f ".env.prod" ]; then
  cp deploy/.env.prod .env.prod
  echo "    Copié deploy/.env.prod -> .env.prod — VÉRIFIEZ les mots de passe."
fi

echo "==> Démarrage de la stack (mysql, backend, fedapay, caddy)"
docker compose -f docker-compose.prod.yml --env-file .env.prod up -d --build

echo "==> Vérification des conteneurs"
docker compose -f docker-compose.prod.yml --env-file .env.prod ps

echo ""
echo "Terminé. Suivez le journal avec :"
echo "  docker compose -f docker-compose.prod.yml --env-file .env.prod logs -f"