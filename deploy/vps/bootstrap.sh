#!/usr/bin/env bash
set -euo pipefail

# Usage:
#   sudo bash deploy/vps/bootstrap.sh your-domain.com /opt/offbeat/OFFBEAT

DOMAIN="${1:-_}"
APP_DIR="${2:-/opt/offbeat/OFFBEAT}"

if [[ "$EUID" -ne 0 ]]; then
  echo "Run as root: sudo bash deploy/vps/bootstrap.sh <domain> <app_dir>"
  exit 1
fi

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y curl git nginx python3 python3-venv python3-pip build-essential rsync

if ! command -v node >/dev/null 2>&1; then
  curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
  apt-get install -y nodejs
fi

if [[ ! -d "$APP_DIR" ]]; then
  echo "App directory not found: $APP_DIR"
  echo "Clone your repo there first, then rerun."
  exit 1
fi

cd "$APP_DIR"

# install app dependencies
npm --prefix api ci
npm --prefix client ci

# prepare python venv for ML
python3 -m venv .venv
"$APP_DIR"/.venv/bin/pip install --upgrade pip
"$APP_DIR"/.venv/bin/pip install -r ml/requirements.txt

# production env files
if [[ ! -f api/.env ]]; then
  cp api/.env.production.example api/.env
fi
if [[ ! -f client/.env.production ]]; then
  cp client/.env.production.example client/.env.production
fi

# build frontend and publish static files
npm --prefix client run build
mkdir -p /var/www/offbeat/client
rsync -a --delete client/dist/ /var/www/offbeat/client/
chown -R www-data:www-data /var/www/offbeat

# install systemd units
sed "s|__APP_DIR__|$APP_DIR|g" deploy/vps/offbeat-api.service > /etc/systemd/system/offbeat-api.service
sed "s|__APP_DIR__|$APP_DIR|g" deploy/vps/offbeat-ml.service > /etc/systemd/system/offbeat-ml.service

# install nginx config
if [[ "$DOMAIN" == "_" ]]; then
  DOMAIN="_"
fi
sed "s|__DOMAIN__|$DOMAIN|g" deploy/vps/offbeat-nginx.conf > /etc/nginx/sites-available/offbeat
ln -sf /etc/nginx/sites-available/offbeat /etc/nginx/sites-enabled/offbeat
rm -f /etc/nginx/sites-enabled/default

nginx -t
systemctl daemon-reload
systemctl enable --now offbeat-api
systemctl enable --now offbeat-ml
systemctl restart nginx

echo "Deployment bootstrap complete."
echo "Next:"
echo "1) Edit $APP_DIR/api/.env with production secrets"
echo "2) Rebuild frontend after env changes: npm --prefix client run build && rsync -a --delete client/dist/ /var/www/offbeat/client/"
echo "3) Restart services: systemctl restart offbeat-api offbeat-ml nginx"
