#!/bin/bash
set -e
REMOTE_DIR="REMOTE_DIR_PLACEHOLDER"
REMOTE_PORT="REMOTE_PORT_PLACEHOLDER"
PM2_NAME="PM2_NAME_PLACEHOLDER"

echo "=== Backup data ==="
if [ -d "$REMOTE_DIR/data" ]; then
  cp -r "$REMOTE_DIR/data" /tmp/ChatBill-data-backup
  echo "  Backed up $(ls /tmp/ChatBill-data-backup 2>/dev/null | wc -l) data files"
else
  echo "  No existing data"
fi

if [ -f "$REMOTE_DIR/service-account.json" ]; then
  cp "$REMOTE_DIR/service-account.json" /tmp/ChatBill-sa-backup.json
  echo "  Backed up service-account.json"
fi

echo "=== Extract code ==="
rm -rf "$REMOTE_DIR"
mkdir -p "$REMOTE_DIR"
tar -xzf /tmp/ChatBill-deploy.tar.gz -C "$REMOTE_DIR"
mkdir -p "$REMOTE_DIR/data"

echo "=== Restore data ==="
if [ -d /tmp/ChatBill-data-backup ]; then
  cp -r /tmp/ChatBill-data-backup/. "$REMOTE_DIR/data/"
  rm -rf /tmp/ChatBill-data-backup
  echo "  Restored"
fi

if [ -f /tmp/ChatBill-sa-backup.json ]; then
  cp /tmp/ChatBill-sa-backup.json "$REMOTE_DIR/service-account.json"
  echo "  Restored service-account.json"
elif [ -f /tmp/ChatBill-service-account.json ]; then
  cp /tmp/ChatBill-service-account.json "$REMOTE_DIR/service-account.json"
  echo "  Restored service-account.json from upload"
fi

echo "=== npm install ==="
cd "$REMOTE_DIR"
npm install --production

echo "=== Firewall ==="
sudo iptables -I INPUT -p tcp --dport 8080 -j ACCEPT 2>/dev/null || true
command -v ufw &>/dev/null && sudo ufw allow 8080/tcp 2>/dev/null || true

echo "=== Install nginx ==="
if ! command -v nginx &>/dev/null; then
  sudo apt-get install -y nginx
fi

echo "=== Configure nginx reverse proxy (single server block - no conflict) ==="
MAP_B64="$(echo -n 'map $http_upgrade $connection_upgrade {
    default upgrade;
    ""      close;
}' | base64 -w0)"
echo "$MAP_B64" | base64 -d | sudo tee /etc/nginx/conf.d/chatbill_map.conf > /dev/null

# Single unified server block using URI-based routing:
# - /chatbill/* -> ChatBill server (port REMOTE_PORT)
# - all other paths -> AirMomo server (port 8002)
# This avoids the server_name conflict from having two "server_name _" blocks
UNIFIED_B64="$(cat << 'HEREDOC' | base64 -w0
# Unified server: path-based routing to avoid server_name _ conflict
server {
    listen 80 default_server;
    listen [::]:80 default_server;
    server_name _;

    client_max_body_size 5m;

    # ChatBill: /chatbill/* path -> strip prefix and proxy to ChatBill PM2 server
    location /chatbill/ {
        rewrite ^/chatbill(/.*)$ $1 break;
        proxy_pass http://127.0.0.1:REMOTE_PORT_PLACEHOLDER;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection $connection_upgrade;
        proxy_read_timeout 86400;
        proxy_connect_timeout 60s;
    }

    # AirMomo: all other paths -> AirMomo PM2 server (port 8002)
    location / {
        proxy_pass http://127.0.0.1:REMOTE_PORT_PLACEHOLDER;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection $connection_upgrade;
        proxy_read_timeout 86400;
        proxy_connect_timeout 60s;
    }
}
HEREDOC
)"

# Replace placeholder in the decoded config
UNIFIED_B64_REPLACED=$(echo "$UNIFIED_B64" | base64 -d | sed "s/REMOTE_PORT_PLACEHOLDER/$REMOTE_PORT/g" | base64 -w0)
echo "$UNIFIED_B64_REPLACED" | base64 -d | sudo tee /etc/nginx/sites-available/chatbill_unified > /dev/null

# Remove old individual configs, enable unified
sudo rm -f /etc/nginx/sites-enabled/airmomo
sudo rm -f /etc/nginx/sites-enabled/chatbill
sudo rm -f /etc/nginx/sites-enabled/default
sudo ln -sf /etc/nginx/sites-available/chatbill_unified /etc/nginx/sites-enabled/chatbill_unified
sudo nginx -t && sudo systemctl reload nginx

echo "=== Start PM2 with ecosystem ==="
pm2 delete "$PM2_NAME" 2>/dev/null || true
sleep 1
pm2 start "$REMOTE_DIR/ecosystem.config.js"
pm2 save
sleep 2
curl -s http://localhost:"$REMOTE_PORT"/health
