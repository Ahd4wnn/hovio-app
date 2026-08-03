# Deploying the Hovio API to the Hostinger VPS

systemd + venv, no Docker, matching `deploy/hovio-api.service`. Run as a
sudo-capable user; the app itself runs under a dedicated `hovio` service
account.

This VPS already hosts other sites (plantbill on :8000, bmwholistics API on
:8001, bakeryapi on :4100, tuff on :3001) — **Hovio's uvicorn binds to
127.0.0.1:8002**, chosen specifically to avoid those. If you ever add another
app on this box, check `ss -tlnp` first. Only python3.12 is installed here
(no 3.11), which is fine — nothing in this codebase needs 3.11 specifically.

## 1. One-time server setup

```bash
sudo apt update && sudo apt install -y python3.12-venv nginx
sudo useradd --system --home /opt/hovio --shell /usr/sbin/nologin hovio
sudo mkdir -p /opt/hovio
sudo chown hovio:hovio /opt/hovio
```

## 2. Get the code onto the box

```bash
sudo -u hovio git clone https://github.com/Ahd4wnn/hovio-app.git /opt/hovio/app
```

(Re-deploys: `cd /opt/hovio/app && sudo -u hovio git pull` then restart the service — step 6.)

## 3. Python environment

```bash
cd /opt/hovio/app/api
sudo -u hovio python3.12 -m venv .venv
sudo -u hovio .venv/bin/pip install -r requirements.txt
```

## 4. `.env`

Create `/opt/hovio/app/api/.env` (owned by `hovio`, `chmod 600`) with the
same keys as local dev: `SUPABASE_URL`, `SUPABASE_ANON_KEY`,
`SUPABASE_SERVICE_KEY`, `SUPABASE_JWT_SECRET`, `OPENAI_API_KEY`,
`HOVIO_MASTER_KEY`, `ALLOWED_ORIGINS` (set this to the real app's origin,
not `localhost`), and `ADMIN_API_KEY` if you want the dashboard live in
production.

**Never `git push` this file or paste it into chat** — copy it directly
(`scp`) from a machine that already has it.

## 5. systemd service

```bash
sudo cp /opt/hovio/src/deploy/hovio-api.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now hovio-api
sudo systemctl status hovio-api
```

## 6. nginx + TLS

certbot is already installed on this box (used by the other sites).

```bash
sudo cp /opt/hovio/app/deploy/nginx-hovio-api.conf /etc/nginx/sites-available/hovio-api
sudo ln -s /etc/nginx/sites-available/hovio-api /etc/nginx/sites-enabled/
sudo nginx -t && sudo systemctl reload nginx
sudo certbot --nginx -d api.tryhovio.com   # rewrites the config in place with the TLS block
```

## 7. Verify

```bash
curl https://api.tryhovio.com/health
# {"status":"ok"}
```

## Redeploying after a code change

```bash
cd /opt/hovio/app && sudo -u hovio git pull
sudo -u hovio /opt/hovio/app/api/.venv/bin/pip install -r /opt/hovio/app/api/requirements.txt
sudo systemctl restart hovio-api
```
