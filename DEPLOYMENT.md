# Deployment Guide (Frontend + API + ML)

This document covers practical deployment options for the current project structure.

## Preferred stack

- **Frontend:** Netlify (from `client/`)
- **Backend API:** Render/Railway (from `api/`)
- **ML service:** separate Python host (Render/Railway/VM) for `ml/tourism_knn_api.py`

---

## 1) Backend API deployment (`api/`)

### Required environment variables

Use the same keys expected in `api/index.js` and controllers:

- `NODE_ENV=production`
- `PORT=8001` (platform may override)
- `DB_URL=<mongodb-connection-string>`
- `MYSQL_HOST=<host>`
- `MYSQL_USER=<user>`
- `MYSQL_PASSWORD=<password>`
- `MYSQL_DATABASE=<database>`
- `JWT_SECRET=<secure-value>`
- `SESSION_SECRET=<secure-value>`
- `COOKIE_TIME=7`
- `CLIENT_URL=https://<your-frontend-domain>`
- `CLOUDINARY_NAME=<value>`
- `CLOUDINARY_API_KEY=<value>`
- `CLOUDINARY_API_SECRET=<value>`

### Health check

After deploy, verify:

- `GET /` returns `{ status: "ok" }`

---

## 2) Frontend deployment (`client/`)

Build command:

- `npm run build`

Publish directory:

- `dist`

Required environment variables:

- `VITE_BASE_URL=https://<api-domain>`
- `VITE_ML_API_URL=https://<ml-domain>`

---

## 3) ML service deployment (`ml/`)

Deploy `ml/tourism_knn_api.py` as a separate Python web service.

Recommended:

- expose service on a public HTTPS URL
- set `VITE_ML_API_URL` in frontend to that URL
- monitor request timeout/fallback behavior (frontend already has fallback to Node chatbot endpoints)

---

## 4) VPS deployment (Ubuntu + Nginx + systemd)

This repository now includes a ready VPS deployment kit:

- `deploy/vps/bootstrap.sh`
- `deploy/vps/offbeat-api.service`
- `deploy/vps/offbeat-ml.service`
- `deploy/vps/offbeat-nginx.conf`
- `api/.env.production.example`
- `client/.env.production.example`
- `ml/requirements.txt`

### Prerequisites

- Ubuntu VPS (22.04+ recommended)
- Domain pointed to VPS public IP
- Repo cloned on VPS (example path: `/opt/offbeat/OFFBEAT`)

### Run bootstrap once

From the repository root on VPS:

```bash
sudo bash deploy/vps/bootstrap.sh your-domain.com /opt/offbeat/OFFBEAT
```

What it does:

- installs Node.js, Python, Nginx, and build tools
- installs API/client npm packages
- creates Python venv and installs `ml/requirements.txt`
- builds frontend and publishes static files to `/var/www/offbeat/client`
- installs systemd services for API + ML
- installs Nginx config with `/api` and `/ml` reverse proxies
- starts services

### Set production environment values

Edit and set real values:

- `api/.env`
- `client/.env.production`

Then apply frontend env changes and restart:

```bash
npm --prefix client run build
sudo rsync -a --delete client/dist/ /var/www/offbeat/client/
sudo systemctl restart offbeat-api offbeat-ml nginx
```

### Health checks on VPS

```bash
curl -s http://127.0.0.1:8001/
curl -s http://127.0.0.1:5001/health
curl -I http://127.0.0.1/
```

### Enable HTTPS (recommended)

```bash
sudo apt-get install -y certbot python3-certbot-nginx
sudo certbot --nginx -d your-domain.com
```

### Logs and operations

```bash
sudo systemctl status offbeat-api offbeat-ml nginx
sudo journalctl -u offbeat-api -f
sudo journalctl -u offbeat-ml -f
```

### Deploy updates after git pull

```bash
git pull
npm --prefix api ci
npm --prefix client ci
npm --prefix client run build
sudo rsync -a --delete client/dist/ /var/www/offbeat/client/
./.venv/bin/pip install -r ml/requirements.txt
sudo systemctl restart offbeat-api offbeat-ml nginx
```

---

## Temporary sharing (demo)

Use ngrok/cloudflared for temporary public URLs when you need quick testing without full deployment.

Remember to update:

- `CLIENT_URL` in API env
- `VITE_BASE_URL` / `VITE_ML_API_URL` in frontend env

---

## Deployment checklist

- [ ] API env keys added correctly
- [ ] Frontend env keys added correctly
- [ ] CORS allows deployed frontend origin (`CLIENT_URL`)
- [ ] API health endpoint reachable
- [ ] Login/register flow tested
- [ ] Chatbot and planner tested with ML URL set
- [ ] Image upload paths validated (Cloudinary)

---

## Common pitfalls

1. **Wrong env key name** (for example using `MONGODB_URI` while code expects `DB_URL`).
2. **Missing comma-separated origins in `CLIENT_URL`** when multiple domains are used.
3. **ML URL not set**, causing avoidable fallback-only behavior.
4. **Cookie/session issues** when `NODE_ENV=production` without correct HTTPS domain setup.
