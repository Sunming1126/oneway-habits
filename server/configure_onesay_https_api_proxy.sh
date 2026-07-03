#!/usr/bin/env bash
set -euo pipefail

REMOTE_USER="${REMOTE_USER:-ubuntu}"
REMOTE_HOST="${REMOTE_HOST:-43.173.103.77}"
SSH_PORT="${SSH_PORT:-22}"
DOMAIN="${DOMAIN:-onesay.top}"
WWW_DOMAIN="${WWW_DOMAIN:-www.onesay.top}"
SITE_ROOT="${SITE_ROOT:-/var/www/onesay-site}"
API_PORT="${API_PORT:-8013}"
NGINX_SITE="/etc/nginx/sites-available/${DOMAIN}"

ssh \
  -p "$SSH_PORT" \
  -o ServerAliveInterval=20 \
  -o ServerAliveCountMax=6 \
  "$REMOTE_USER@$REMOTE_HOST" \
  "bash -s" -- "$DOMAIN" "$WWW_DOMAIN" "$SITE_ROOT" "$API_PORT" "$NGINX_SITE" <<'REMOTE_SCRIPT'
set -euo pipefail

DOMAIN="$1"
WWW_DOMAIN="$2"
SITE_ROOT="$3"
API_PORT="$4"
NGINX_SITE="$5"
BACKUP="${NGINX_SITE}.bak.$(date +%Y%m%d%H%M%S)"

echo "== Backup nginx site =="
if [ -f "$NGINX_SITE" ]; then
  sudo cp "$NGINX_SITE" "$BACKUP"
  echo "Backup: $BACKUP"
fi

echo "== Write HTTPS static site + API proxy config =="
sudo tee "$NGINX_SITE" >/dev/null <<NGINX
server {
    server_name ${DOMAIN} ${WWW_DOMAIN};

    root ${SITE_ROOT};
    index index.html;
    client_max_body_size 10m;

    location /api/ {
        proxy_pass http://127.0.0.1:${API_PORT};
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_read_timeout 60s;
        proxy_connect_timeout 10s;
    }

    location /health {
        proxy_pass http://127.0.0.1:${API_PORT}/health;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }

    location /ws {
        proxy_pass http://127.0.0.1:${API_PORT};
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_read_timeout 86400;
    }

    location / {
        try_files \$uri \$uri/ /index.html;
    }

    listen [::]:443 ssl ipv6only=on;
    listen 443 ssl;
    ssl_certificate /etc/letsencrypt/live/${DOMAIN}/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/${DOMAIN}/privkey.pem;
    include /etc/letsencrypt/options-ssl-nginx.conf;
    ssl_dhparam /etc/letsencrypt/ssl-dhparams.pem;
}

server {
    if (\$host = ${WWW_DOMAIN}) {
        return 301 https://\$host\$request_uri;
    }

    if (\$host = ${DOMAIN}) {
        return 301 https://\$host\$request_uri;
    }

    listen 80;
    listen [::]:80;

    server_name ${DOMAIN} ${WWW_DOMAIN};
    return 404;
}
NGINX

sudo ln -sf "$NGINX_SITE" "/etc/nginx/sites-enabled/${DOMAIN}"
echo "== Test and reload nginx =="
sudo nginx -t
sudo systemctl reload nginx

echo "== Check local backend =="
curl -fsS "http://127.0.0.1:${API_PORT}/health"
echo

echo "== Check public HTTPS proxy =="
curl -fsS "https://${DOMAIN}/health"
echo
REMOTE_SCRIPT
