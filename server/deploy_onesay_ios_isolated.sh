#!/usr/bin/env bash
set -euo pipefail

REMOTE_USER="${REMOTE_USER:-ubuntu}"
REMOTE_HOST="${REMOTE_HOST:-43.173.103.77}"
SSH_PORT="${SSH_PORT:-22}"
REMOTE_DIR="${REMOTE_DIR:-/var/www/onesay-ios}"
REMOTE_PORT="${REMOTE_PORT:-8013}"
PM2_NAME="${PM2_NAME:-onesay-ios-server}"
ARCHIVE="/tmp/onesay-ios-server.tar.gz"

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

echo "== Package server code =="
COPYFILE_DISABLE=1 tar -czf "$ARCHIVE" -C "$ROOT_DIR/server" .

echo "== Upload to $REMOTE_USER@$REMOTE_HOST:$SSH_PORT =="
if ! scp \
  -P "$SSH_PORT" \
  -o ServerAliveInterval=20 \
  -o ServerAliveCountMax=3 \
  "$ARCHIVE" "$REMOTE_USER@$REMOTE_HOST:/tmp/onesay-ios-server.tar.gz"; then
  echo "== scp failed, retry upload over plain ssh stream =="
  cat "$ARCHIVE" | ssh \
    -p "$SSH_PORT" \
    -o ServerAliveInterval=20 \
    -o ServerAliveCountMax=3 \
    "$REMOTE_USER@$REMOTE_HOST" \
    "cat > /tmp/onesay-ios-server.tar.gz"
fi

echo "== Deploy isolated iOS backend =="
ssh \
  -p "$SSH_PORT" \
  -o ServerAliveInterval=20 \
  -o ServerAliveCountMax=6 \
  "$REMOTE_USER@$REMOTE_HOST" \
  "bash -s" -- "$REMOTE_DIR" "$REMOTE_PORT" "$PM2_NAME" <<'REMOTE_SCRIPT'
set -euo pipefail

REMOTE_DIR="$1"
REMOTE_PORT="$2"
PM2_NAME="$3"
TS="$(date +%Y%m%d%H%M%S)"
RELEASE_DIR="$REMOTE_DIR/releases/$TS"
SHARED_DATA="$REMOTE_DIR/data"
ENV_FILE="$REMOTE_DIR/.env"

echo "== Prepare directories =="
sudo mkdir -p "$REMOTE_DIR/releases" "$SHARED_DATA"
sudo chown -R "$USER":"$USER" "$REMOTE_DIR"

echo "== Extract release =="
mkdir -p "$RELEASE_DIR"
tar -xzf /tmp/onesay-ios-server.tar.gz -C "$RELEASE_DIR"
ln -sfn "$SHARED_DATA" "$RELEASE_DIR/data"
if [ -f "$REMOTE_DIR/service-account.json" ]; then
  ln -sfn "$REMOTE_DIR/service-account.json" "$RELEASE_DIR/service-account.json"
fi

echo "== Install dependencies =="
cd "$RELEASE_DIR"
npm install --omit=dev --no-audit --no-fund

echo "== Write PM2 config =="
if [ -f "$ENV_FILE" ]; then
  set -a
  . "$ENV_FILE"
  set +a
fi

cat > "$REMOTE_DIR/ecosystem.config.js" <<EOF
module.exports = {
  apps: [{
    name: '$PM2_NAME',
    script: 'index.js',
    cwd: '$RELEASE_DIR',
    env: {
      PORT: $REMOTE_PORT,
      NODE_ENV: 'production',
      SMTP_HOST: process.env.SMTP_HOST || '',
      SMTP_PORT: process.env.SMTP_PORT || '',
      SMTP_SECURE: process.env.SMTP_SECURE || '',
      SMTP_USER: process.env.SMTP_USER || '',
      SMTP_PASS: process.env.SMTP_PASS || '',
      MAIL_FROM: process.env.MAIL_FROM || '',
      EMAIL_CODE_DEBUG: process.env.EMAIL_CODE_DEBUG || '',
      APPLE_ISSUER_ID: process.env.APPLE_ISSUER_ID || '',
      APPLE_KEY_ID: process.env.APPLE_KEY_ID || '',
      APPLE_BUNDLE_ID: process.env.APPLE_BUNDLE_ID || '',
      APPLE_PRIVATE_KEY: process.env.APPLE_PRIVATE_KEY || ''
    },
    instances: 1,
    exec_mode: 'fork',
    autorestart: true,
    watch: false
  }]
};
EOF

echo "== Start or reload PM2 app =="
if ! command -v pm2 >/dev/null 2>&1; then
  sudo npm install -g pm2
fi
pm2 startOrReload "$REMOTE_DIR/ecosystem.config.js" --only "$PM2_NAME"
pm2 save

echo "== Health check =="
sleep 2
curl -fsS "http://127.0.0.1:$REMOTE_PORT/health"
echo

echo "== Done. Public URL should be http://43.173.103.77:$REMOTE_PORT/health after firewall/security-group opens the port. =="
REMOTE_SCRIPT
