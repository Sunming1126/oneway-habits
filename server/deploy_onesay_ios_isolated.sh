#!/usr/bin/env bash
set -euo pipefail

REMOTE_USER="${REMOTE_USER:-ubuntu}"
REMOTE_HOST="${REMOTE_HOST:-43.173.103.77}"
SSH_PORT="${SSH_PORT:-22}"
REMOTE_DIR="${REMOTE_DIR:-/var/www/onesay-ios}"
REMOTE_PORT="${REMOTE_PORT:-8013}"
PM2_NAME="${PM2_NAME:-onesay-ios-server}"
EXPECTED_APPLE_BUNDLE_ID="${EXPECTED_APPLE_BUNDLE_ID:-}"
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
  "bash -s" -- "$REMOTE_DIR" "$REMOTE_PORT" "$PM2_NAME" "$EXPECTED_APPLE_BUNDLE_ID" <<'REMOTE_SCRIPT'
set -euo pipefail

REMOTE_DIR="$1"
REMOTE_PORT="$2"
PM2_NAME="$3"
EXPECTED_APPLE_BUNDLE_ID="$4"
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
# tar 包可能自带 data/ 目录（本地开发产物），ln -sfn 对已存在的目录不会替换，
# 而是建成嵌套 data/data 软链，导致后端读 data/users.json 读到空目录。
# 先删掉 release 里解压出的 data 目录（如存在），再建软链到共享数据目录。
rm -rf "$RELEASE_DIR/data"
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

if [ -n "$EXPECTED_APPLE_BUNDLE_ID" ] && \
   [ "${APPLE_BUNDLE_ID:-}" != "$EXPECTED_APPLE_BUNDLE_ID" ]; then
  echo "APPLE_BUNDLE_ID mismatch: expected $EXPECTED_APPLE_BUNDLE_ID" >&2
  exit 1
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

# 先按新 ecosystem.config.js 启动；若该进程已存在，pm2 start 对已存在名字会报错，
# 这时 delete 旧定义（释放旧的 cwd/script path 绑定）再按新配置启动。
# 不能用 startOrReload：它对已存在进程只 reload，不会更新 cwd，导致
# 新 release 解压好了、PM2 却还跑旧目录的代码。
if ! pm2 start "$REMOTE_DIR/ecosystem.config.js" --only "$PM2_NAME" 2>/dev/null; then
  echo "== Existing process found, restarting with new release cwd =="
  pm2 delete "$PM2_NAME" 2>/dev/null || true
  pm2 start "$REMOTE_DIR/ecosystem.config.js" --only "$PM2_NAME"
fi
pm2 save

echo "== Health check =="
sleep 2
curl -fsS "http://127.0.0.1:$REMOTE_PORT/health"
echo

echo "== Done. Public URL should be http://43.173.103.77:$REMOTE_PORT/health after firewall/security-group opens the port. =="
REMOTE_SCRIPT
