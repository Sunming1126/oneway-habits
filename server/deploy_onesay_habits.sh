#!/usr/bin/env bash
set -euo pipefail

# Safe deployment entrypoint for the standalone habits app backend. Keeping
# these values here prevents accidentally publishing membership changes to the
# legacy OneSay instance on port 8013.
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

export REMOTE_DIR="${REMOTE_DIR:-/var/www/onesay-habits}"
export REMOTE_PORT="${REMOTE_PORT:-8023}"
export PM2_NAME="${PM2_NAME:-onesay-habits-server}"
export EXPECTED_APPLE_BUNDLE_ID="${EXPECTED_APPLE_BUNDLE_ID:-com.caoyuming.onesayhabits}"

exec "$SCRIPT_DIR/deploy_onesay_ios_isolated.sh" "$@"
