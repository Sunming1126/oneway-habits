const https = require('https');
const fs = require('fs');

// Dynamically locate jsonwebtoken (run from /tmp, find it in a release dir)
let jwt = null;
try { jwt = require('jsonwebtoken'); } catch (e) {}
if (!jwt) {
  const releasesDir = '/var/www/onesay-ios/releases';
  if (fs.existsSync(releasesDir)) {
    const dirs = fs.readdirSync(releasesDir).sort().reverse();
    for (const d of dirs) {
      try {
        jwt = require(releasesDir + '/' + d + '/node_modules/jsonwebtoken');
        break;
      } catch (e2) {}
    }
  }
}
if (!jwt) { console.error('jsonwebtoken not found'); process.exit(1); }

// Read from process.env — must `source .env` before running.
const issuerId = process.env.APPLE_ISSUER_ID;
const keyId = process.env.APPLE_KEY_ID;
const bundleId = process.env.APPLE_BUNDLE_ID;
const privateKey = process.env.APPLE_PRIVATE_KEY;

if (!issuerId || !keyId || !bundleId || !privateKey) {
  console.error('Missing APPLE_* env vars. Run: set -a; source /var/www/onesay-ios/.env; set +a');
  process.exit(1);
}

const token = jwt.sign(
  {
    iss: issuerId,
    iat: Math.floor(Date.now() / 1000),
    exp: Math.floor(Date.now() / 1000) + 300,
    aud: 'appstoreconnect-v1',
    bid: bundleId,
  },
  privateKey,
  { algorithm: 'ES256', header: { alg: 'ES256', kid: keyId, typ: 'JWT' } }
);

const origTxId = process.argv[2] || '2000001197635213';
const host = 'api.storekit-sandbox.itunes.apple.com';

https.get(
  {
    host,
    path: '/inApps/v1/subscriptions/' + origTxId,
    headers: { Authorization: 'Bearer ' + token },
  },
  (r) => {
    let b = '';
    r.on('data', (d) => (b += d));
    r.on('end', () => {
      console.log('status:', r.statusCode);
      console.log('body:', b);
    });
  }
).on('error', (e) => console.error('err:', e));
