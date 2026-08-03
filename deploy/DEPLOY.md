# Deploying the Hovio API to the Hostinger VPS

systemd + venv, no Docker, matching `deploy/hovio-api.service`. Run as a
sudo-capable user; the app itself runs under a dedicated `hovio` service
account.

## 1. One-time server setup

```bash
sudo apt update && sudo apt install -y python3.11 python3.11-venv nginx
sudo useradd --system --home /opt/hovio --shell /usr/sbin/nologin hovio
sudo mkdir -p /opt/hovio
sudo chown hovio:hovio /opt/hovio
```

## 2. Get the code onto the box

```bash
sudo -u hovio git clone https://github.com/Ahd4wnn/hovio-app.git /opt/hovio/src
sudo -u hovio cp -r /opt/hovio/src/api /opt/hovio/api
```

(Re-deploys: `cd /opt/hovio/src && sudo -u hovio git pull && sudo -u hovio cp -r api/* /opt/hovio/api/` then restart the service — step 6.)

## 3. Python environment

```bash
cd /opt/hovio/api
sudo -u hovio python3.11 -m venv .venv
sudo -u hovio .venv/bin/pip install -r requirements.txt
```

## 4. `.env`

Create `/opt/hovio/api/.env` (root-owned, `chmod 600`, readable by the
`hovio` user via `chown hovio:hovio`) with the same keys as local dev:
`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_KEY`,
`SUPABASE_JWT_SECRET`, `OPENAI_API_KEY`, `HOVIO_MASTER_KEY`,
`ALLOWED_ORIGINS` (set this to the real app's origin, not `localhost`), and
`ADMIN_API_KEY` if you want the dashboard live in production.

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

```bash
sudo cp /opt/hovio/src/deploy/nginx-hovio-api.conf /etc/nginx/sites-available/hovio-api
# edit server_name to the real domain first
sudo ln -s /etc/nginx/sites-available/hovio-api /etc/nginx/sites-enabled/
sudo nginx -t && sudo systemctl reload nginx
sudo apt install -y certbot python3-certbot-nginx
sudo certbot --nginx -d api.example.com   # rewrites the config in place with the TLS block
```

## 7. Verify

```bash
curl https://api.example.com/health
# {"status":"ok"}
```

## Redeploying after a code change

```bash
cd /opt/hovio/src && sudo -u hovio git pull
sudo -u hovio cp -r api/* /opt/hovio/api/
sudo -u hovio /opt/hovio/api/.venv/bin/pip install -r /opt/hovio/api/requirements.txt
sudo systemctl restart hovio-api
```
