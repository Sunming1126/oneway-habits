#!/usr/bin/env bash
set -euo pipefail

REMOTE_USER="${REMOTE_USER:-ubuntu}"
REMOTE_HOST="${REMOTE_HOST:-43.173.103.77}"
SSH_PORT="${SSH_PORT:-22}"
REMOTE_DIR="${REMOTE_DIR:-/var/www/onesay-habits}"
PM2_NAME="${PM2_NAME:-onesay-habits-server}"

if [[ "${1:-}" != "--apply" ]]; then
  cat <<EOF
Clears subscription entitlement fields for every user on the habits app backend:
  $REMOTE_USER@$REMOTE_HOST:$REMOTE_DIR/data/users.json

This only resets server-side membership. It does NOT cancel Apple sandbox
subscriptions. To re-test a fresh sandbox purchase:
  1. Use a new Sandbox tester in App Store Connect, or
  2. Cancel the subscription in Settings > Apple ID > Subscriptions and wait
     for the accelerated sandbox period to expire.

Run:
  bash server/reset_habits_subscriptions.sh --apply
EOF
  exit 0
fi

ssh \
  -p "$SSH_PORT" \
  -o ServerAliveInterval=20 \
  -o ServerAliveCountMax=6 \
  "$REMOTE_USER@$REMOTE_HOST" \
  "bash -s" -- "$REMOTE_DIR" "$PM2_NAME" <<'REMOTE_SCRIPT'
set -euo pipefail

REMOTE_DIR="$1"
PM2_NAME="$2"
DATA_FILE="$REMOTE_DIR/data/users.json"
BACKUP_DIR="$REMOTE_DIR/backups"
TS="$(date +%Y%m%d%H%M%S)"

if [ ! -f "$DATA_FILE" ]; then
  echo "users.json not found: $DATA_FILE" >&2
  exit 1
fi

mkdir -p "$BACKUP_DIR"
cp "$DATA_FILE" "$BACKUP_DIR/users.before-subscription-reset.$TS.json"
echo "Backup: $BACKUP_DIR/users.before-subscription-reset.$TS.json"

node - "$DATA_FILE" <<'NODE'
const fs = require('fs');

const file = process.argv[2];
const users = JSON.parse(fs.readFileSync(file, 'utf8') || '{}');
let changed = 0;

for (const user of Object.values(users)) {
  if (!user || typeof user !== 'object') continue;

  const hadSubscription =
    user.isPremium === true ||
    user.subscriptionType ||
    user.subscriptionExpiry ||
    user.purchaseToken ||
    user.purchasePlatform ||
    user.productId ||
    user.purchaseId ||
    user.appleOriginalTransactionId ||
    user.appleTransactionId ||
    user.appleTransactionKey ||
    user.appleReceiptHash ||
    user.appAccountToken ||
    user.appleReceiptData ||
    user.appleEnvironment;

  user.isPremium = false;
  user.subscriptionType = null;
  user.subscriptionExpiry = 0;
  user.purchaseToken = null;
  user.purchasePlatform = null;
  user.productId = null;
  user.purchaseId = null;
  user.appleOriginalTransactionId = null;
  user.appleTransactionId = null;
  user.appleTransactionKey = null;
  user.appleReceiptHash = null;
  user.appAccountToken = null;
  user.appleReceiptData = null;
  user.appleEnvironment = null;
  user.updatedAt = new Date().toISOString();

  if (hadSubscription) changed += 1;
}

fs.writeFileSync(file, JSON.stringify(users, null, 2));
console.log(`Cleared subscription fields for ${changed} user(s).`);
NODE

if command -v pm2 >/dev/null 2>&1; then
  pm2 reload "$PM2_NAME" || true
  pm2 save || true
fi

echo "Done."
REMOTE_SCRIPT
