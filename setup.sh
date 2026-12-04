#!/bin/bash
# RevisionDeck server setup — run once after first deploy
# Usage: bash ~/domains/fakepicker.com/public_html/revision/setup.sh

BACKEND_DIR="$HOME/domains/fakepicker.com/public_html/revision/backend"

echo "==> Moving to backend dir..."
cd "$BACKEND_DIR" || { echo "ERROR: backend dir not found"; exit 1; }

echo "==> Running composer install..."
composer install --no-dev --optimize-autoloader

echo ""
echo "==> Done! Now create .env from .env.example:"
echo "    cp .env.example .env && nano .env"
echo ""
echo "==> Test: curl https://revision.fakepicker.com/health"
