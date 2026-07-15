const express = require('express');
const http    = require('http');
const WebSocket = require('ws');
const fs   = require('fs');
const path = require('path');
const rateLimit = require('express-rate-limit');
const crypto = require('crypto');
const https = require('https');
const jwt = require('jsonwebtoken');
const { appleAppAccountTokenForUserId } = require('./subscription_utils');
let nodemailer = null;
try {
  nodemailer = require('nodemailer');
} catch (_) {}

const app    = express();
app.set('trust proxy', 1);

const server = http.createServer(app);
const wss    = new WebSocket.Server({ server });
const PORT   = process.env.PORT || 8002;

const SALT = 'ChatBillSecretSalt2024';
function hashPassword(passwordHash) {
  if (!passwordHash) return '';
  return crypto.createHmac('sha256', SALT).update(passwordHash).digest('hex');
}

function normalizeEmail(email) {
  return String(email || '').trim().toLowerCase();
}

function hashEmailCode(email, purpose, code) {
  return crypto
    .createHmac('sha256', SALT)
    .update(`${normalizeEmail(email)}:${purpose}:${String(code || '').trim()}`)
    .digest('hex');
}

// ── Google Play Developer API ─────────────────────────────────
const { google } = require('googleapis');

let _playApi = null;
function getPlayApi() {
  if (_playApi) return _playApi;
  try {
    const creds = process.env.GOOGLE_APPLICATION_CREDENTIALS;
    if (creds && fs.existsSync(creds)) {
      const auth = new google.auth.GoogleAuth({
        keyFile: creds,
        scopes: ['https://www.googleapis.com/auth/androidpublisher'],
      });
      _playApi = google.androidpublisher({ version: 'v3', auth });
    }
  } catch (e) {
    console.error('[PlayAPI] Failed to init Google Play API:', e.message);
  }
  return _playApi;
}

const GOOGLE_PLAY_PACKAGE_NAME = process.env.GOOGLE_PLAY_PACKAGE_NAME || 'com.chatbill.chatbill';

async function verifyGooglePlaySubscription(purchaseToken) {
  const play = getPlayApi();
  if (!play) return null;

  try {
    const resp = await play.purchases.subscriptionsv2.get({
      packageName: GOOGLE_PLAY_PACKAGE_NAME,
      token: purchaseToken,
    });
    const data = resp.data;
    if (!data) return null;
    const state = data.subscriptionState || '';
    const isActive = ['SUBSCRIPTION_STATE_ACTIVE', 'SUBSCRIPTION_STATE_PAUSED', 'SUBSCRIPTION_STATE_GRACE_PERIOD'].includes(state);
    let expiryMs = 0;
    if (data.latestExpiryTimeMillis) {
      expiryMs = parseInt(data.latestExpiryTimeMillis);
    }
    return {
      isActive,
      isEntitlementActive: isActive,
      expiryMs,
      subscriptionState: state,
    };
  } catch (e) {
    console.error('[PlayAPI] verify error:', e.message);
    return null;
  }
}

// ── Monthly usage tracking ───────────────────────────────────
function getMonthKey() {
  return new Date().toISOString().slice(0, 7);
}

function loadMonthlyUsage(userId) {
  const key = getMonthKey();
  const data = load('usage_' + key + '_' + userId);
  return data || { count: 0 };
}

function saveMonthlyUsage(userId, data) {
  const key = getMonthKey();
  save('usage_' + key + '_' + userId, data);
}

const FREE_MONTHLY_LIMIT = 100;
// 这份 index.js 被三个实例共用：
//  - onesay-ios-server(8013, 原 onesay app) 认 onesay_premium_*
//  - onesay-habits-server(8023, 新 habits app) 认 onesayhabits_premium_*
// 两套都放入白名单；Apple 按 Bundle ID 隔离交易，新 app 客户端只能买到
// 自己的商品，不会与原 app 订阅串。chatbill-server(8003, 安卓) 不涉及。
const APPLE_SUBSCRIPTION_PRODUCT_IDS = new Set([
  'onesay_premium_monthly',
  'onesay_premium_yearly',
  'onesayhabits_premium_monthly',
  'onesayhabits_premium_yearly',
]);

// ── App Store Server API ──────────────────────────────────────
function makeAppleApiToken() {
  const issuerId = process.env.APPLE_ISSUER_ID;
  const keyId = process.env.APPLE_KEY_ID;
  const bundleId = process.env.APPLE_BUNDLE_ID;
  const privateKey = process.env.APPLE_PRIVATE_KEY;
  if (!issuerId || !keyId || !bundleId || !privateKey) return null;
  const now = Math.floor(Date.now() / 1000);
  return jwt.sign(
    {
      iss: issuerId,
      iat: now,
      exp: now + 5 * 60,
      aud: 'appstoreconnect-v1',
      bid: bundleId,
    },
    privateKey,
    { algorithm: 'ES256', header: { alg: 'ES256', kid: keyId, typ: 'JWT' } }
  );
}

function appleApiGet(host, requestPath) {
  return new Promise((resolve, reject) => {
    const token = makeAppleApiToken();
    if (!token) { reject(new Error('Apple API credentials not configured')); return; }
    const req = https.get(
      { host, path: requestPath, headers: { Authorization: `Bearer ${token}` } },
      (res) => {
        let body = '';
        res.on('data', (d) => { body += d; });
        res.on('end', () => resolve({ status: res.statusCode, body }));
      }
    );
    req.on('error', reject);
    req.setTimeout(10000, () => { req.destroy(new Error('Apple API timeout')); });
  });
}

// Returns { isActive, expirySec, status } or null on failure.
// status: 1=active, 2=expired, 3=in_billing_retry_period, 4=in_grace_period, 5=revoked
async function verifyAppleSubscription(originalTransactionId, environment, productId) {
  const hosts = environment === 'Sandbox'
    ? ['api.storekit-sandbox.itunes.apple.com']
    : environment === 'Production'
      ? ['api.storekit.itunes.apple.com']
      : [
          'api.storekit.itunes.apple.com',
          'api.storekit-sandbox.itunes.apple.com',
        ];
  try {
    for (const host of hosts) {
      const { status, body } = await appleApiGet(
        host,
        `/inApps/v1/subscriptions/${encodeURIComponent(originalTransactionId)}`
      );
      if (status !== 200) {
        console.error('[AppleAPI] status query failed:', host, status, body);
        continue;
      }
      const parsed = JSON.parse(body);
      const groups = Array.isArray(parsed.data) ? parsed.data : [];
      let best = null;
      for (const group of groups) {
        const txs = Array.isArray(group.lastTransactions) ? group.lastTransactions : [];
        for (const tx of txs) {
          // expiresDate/productId live inside the signedTransactionInfo JWS
          // payload, not as direct fields on lastTransactions.
          const payload = parseAppleSignedTransaction(tx.signedTransactionInfo);
          if (!payload) continue;
          if (productId && payload.productId && payload.productId !== productId) continue;
          const txExpiry = Number(payload.expiresDate || 0);
          if (!best || txExpiry > Number(best.expiresDate || 0)) {
            best = {
              appAccountToken: payload.appAccountToken,
              expiresDate: payload.expiresDate,
              originalTransactionId: payload.originalTransactionId,
              productId: payload.productId,
              transactionId: payload.transactionId,
              status: tx.status,
            };
          }
        }
      }
      if (!best) continue;
      const isActive = best.status === 1 || best.status === 4;
      const expiryMs = Number(best.expiresDate || 0);
      const expirySec = expiryMs > 0 ? Math.floor(expiryMs / 1000) : 0;
      return {
        isActive,
        appAccountToken: normalizeAppleEntitlementValue(best.appAccountToken),
        environment: host.includes('sandbox') ? 'Sandbox' : 'Production',
        expirySec,
        originalTransactionId: normalizeAppleEntitlementValue(best.originalTransactionId),
        productId: normalizeAppleEntitlementValue(best.productId),
        status: best.status,
        transactionId: normalizeAppleEntitlementValue(best.transactionId),
      };
    }
    return null;
  } catch (e) {
    console.error('[AppleAPI] verify error:', e.message);
    return null;
  }
}

function normalizeAppleEntitlementValue(value) {
  const normalized = String(value || '').trim();
  return normalized.length > 0 ? normalized : null;
}

function appleReceiptHash(verificationData) {
  const receipt = normalizeAppleEntitlementValue(verificationData);
  if (!receipt) return null;
  return crypto.createHash('sha256').update(receipt).digest('hex');
}

function decodeBase64UrlJson(segment) {
  try {
    const normalized = String(segment || '').replace(/-/g, '+').replace(/_/g, '/');
    const padded = normalized.padEnd(Math.ceil(normalized.length / 4) * 4, '=');
    return JSON.parse(Buffer.from(padded, 'base64').toString('utf8'));
  } catch (_) {
    return null;
  }
}

function parseAppleSignedTransaction(verificationData) {
  const raw = normalizeAppleEntitlementValue(verificationData);
  if (!raw) return null;
  const parts = raw.split('.');
  if (parts.length < 3) return null;
  return decodeBase64UrlJson(parts[1]);
}

function appleEntitlementKeysFromPayload({
  appleOriginalTransactionId,
  purchaseId,
  verificationData,
  transactionPayload,
}) {
  return [
    normalizeAppleEntitlementValue(transactionPayload?.originalTransactionId),
    normalizeAppleEntitlementValue(transactionPayload?.transactionId),
    normalizeAppleEntitlementValue(appleOriginalTransactionId),
    normalizeAppleEntitlementValue(purchaseId),
    appleReceiptHash(verificationData),
  ].filter(Boolean);
}

function appleEntitlementKeysFromUser(user) {
  return [
    normalizeAppleEntitlementValue(user.appleTransactionKey),
    normalizeAppleEntitlementValue(user.appleOriginalTransactionId),
    normalizeAppleEntitlementValue(user.appleTransactionId),
    normalizeAppleEntitlementValue(user.purchaseId),
    normalizeAppleEntitlementValue(user.appleReceiptHash),
    appleReceiptHash(user.appleReceiptData),
  ].filter(Boolean);
}

function findAppleEntitlementOwner(users, entitlementKeys) {
  const keySet = new Set(entitlementKeys.filter(Boolean));
  if (keySet.size === 0) return null;
  for (const [emailKey, candidate] of Object.entries(users)) {
    const storedKeys = appleEntitlementKeysFromUser(candidate);
    if (storedKeys.some(key => keySet.has(key))) {
      return { emailKey, user: candidate };
    }
  }
  return null;
}

// 从 Apple productId 推导订阅周期（monthly / yearly），用于服务端权威写入
// subscriptionType，而不盲目信任客户端上报的值。
function appleSubscriptionTypeFromProductId(productId) {
  const id = String(productId || '');
  if (id.includes('yearly')) return 'yearly';
  if (id.includes('monthly')) return 'monthly';
  return null;
}

function appleLookupTransactionId(user) {
  if (!user || user.purchasePlatform !== 'ios') return null;
  const storedTransaction = parseAppleSignedTransaction(user.appleReceiptData);
  return (
    normalizeAppleEntitlementValue(user.appleOriginalTransactionId) ||
    normalizeAppleEntitlementValue(user.appleTransactionId) ||
    normalizeAppleEntitlementValue(user.purchaseId) ||
    normalizeAppleEntitlementValue(storedTransaction?.originalTransactionId) ||
    normalizeAppleEntitlementValue(storedTransaction?.transactionId)
  );
}

function isApplePlatformUser(user) {
  return Boolean(user && user.purchasePlatform === 'ios');
}

function isAppleSubscriptionUser(user) {
  return Boolean(appleLookupTransactionId(user));
}

function hasAuthoritativeAppleVerification(user) {
  const status = Number(user && user.appleLastVerificationStatus);
  return (
    Number(user && user.appleLastVerifiedAt) > 0 &&
    Number.isInteger(status) &&
    status >= 1 &&
    status <= 5
  );
}

function applyAppleVerificationToUser(user, verified) {
  const nowSec = Math.floor(Date.now() / 1000);
  const expirySec = Number(verified.expirySec || 0);
  const productId =
    normalizeAppleEntitlementValue(verified.productId) ||
    normalizeAppleEntitlementValue(user.productId);
  const isPremium = verified.isActive === true && expirySec > nowSec;

  user.isPremium = isPremium;
  user.subscriptionExpiry = expirySec;
  user.productId = productId;
  user.subscriptionType =
    appleSubscriptionTypeFromProductId(productId) ||
    user.subscriptionType ||
    null;
  user.appleOriginalTransactionId =
    normalizeAppleEntitlementValue(verified.originalTransactionId) ||
    user.appleOriginalTransactionId ||
    null;
  user.appleTransactionId =
    normalizeAppleEntitlementValue(verified.transactionId) ||
    user.appleTransactionId ||
    null;
  user.appleEnvironment =
    normalizeAppleEntitlementValue(verified.environment) ||
    user.appleEnvironment ||
    null;
  user.appleLastVerifiedAt = Date.now();
  user.appleLastVerificationStatus = verified.status;
  user.appleLastVerificationError = null;
  user.updatedAt = new Date().toISOString();
}

async function refreshAppleSubscriptionUser(user) {
  if (!isAppleSubscriptionUser(user)) return null;
  const verified = await verifyAppleSubscription(
    appleLookupTransactionId(user),
    user.appleEnvironment,
    null,
  );
  if (!verified || !APPLE_SUBSCRIPTION_PRODUCT_IDS.has(verified.productId)) {
    return null;
  }
  applyAppleVerificationToUser(user, verified);
  return verified;
}

// ── Subscription Guardian ─────────────────────────────────────
let _guardianInterval = null;

async function runSubscriptionGuardian() {
  const users = load('users') || {};
  let changed = false;

  for (const emailKey of Object.keys(users)) {
    const user = users[emailKey];
    if (!user) continue;

    try {
      if (isApplePlatformUser(user)) {
        if (!isAppleSubscriptionUser(user)) {
          user.isPremium = false;
          user.appleLastVerificationError = 'missing_transaction_identity';
          user.updatedAt = new Date().toISOString();
          changed = true;
          continue;
        }
        const verified = await refreshAppleSubscriptionUser(user);
        if (verified) {
          console.log(
            `[Guardian] Apple user ${user.id} entitlement=${user.isPremium} ` +
            `expiry=${new Date(user.subscriptionExpiry * 1000).toISOString()}`
          );
          changed = true;
        } else if (!hasAuthoritativeAppleVerification(user)) {
          // Never preserve a legacy entitlement that was created only from a
          // client-estimated or locally decoded expiry.
          user.isPremium = false;
          user.appleLastVerificationError = 'authoritative_verification_required';
          user.updatedAt = new Date().toISOString();
          changed = true;
        }
        continue;
      }

      if (user.isPremium !== true || !user.purchaseToken) continue;
      const verified = await verifyGooglePlaySubscription(user.purchaseToken);
      const stillActive = verified && verified.isEntitlementActive && verified.expiryMs > Date.now();
      const newExpirySec = verified ? Math.floor(verified.expiryMs / 1000) : 0;

      if (!stillActive) {
        console.log(`[Guardian] User ${user.id} subscription expired or invalid, revoking premium.`);
        user.isPremium = false;
        user.subscriptionExpiry = 0;
        changed = true;
      } else if (newExpirySec !== user.subscriptionExpiry) {
        console.log(`[Guardian] User ${user.id} expiry updated to ${new Date(newExpirySec * 1000).toISOString()}`);
        user.subscriptionExpiry = newExpirySec;
        changed = true;
      }
    } catch (e) {
      console.error(`[Guardian] Error verifying user ${user.id}:`, e.message);
    }
  }

  if (changed) save('users', users);
}

function startGuardian() {
  _guardianInterval = setInterval(runSubscriptionGuardian, 30 * 60 * 1000);
  console.log('[Guardian] Subscription guardian started (every 30 min)');
  runSubscriptionGuardian().catch(e => console.error('[Guardian] Initial run error:', e));
}

function stopGuardian() {
  if (_guardianInterval) {
    clearInterval(_guardianInterval);
    _guardianInterval = null;
  }
}

// ── Core ─────────────────────────────────────────────────────

app.use(express.json({ limit: '5mb' }));

const apiLimiter = rateLimit({
  windowMs: 60 * 1000,
  max: 120,
  message: { error: 'Too many requests from this IP, please try again later.' },
  standardHeaders: true,
  legacyHeaders: false,
});

const authLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 30,
  message: { error: 'Too many authentication attempts, please try again after 15 minutes.' },
  standardHeaders: true,
  legacyHeaders: false,
});

app.use('/api/', apiLimiter);
app.use('/api/auth/register', authLimiter);
app.use('/api/auth/login', authLimiter);
app.use('/api/auth/email-code/send', authLimiter);
app.use('/api/auth/email-code/login', authLimiter);
app.use('/api/auth/password/reset', authLimiter);

const DATA_DIR = path.join(__dirname, 'data');
if (!fs.existsSync(DATA_DIR)) fs.mkdirSync(DATA_DIR, { recursive: true });

function load(name) {
  const f = path.join(DATA_DIR, name + '.json');
  try { return JSON.parse(fs.readFileSync(f, 'utf8')); } catch (_) { return null; }
}
function save(name, data) {
  fs.writeFileSync(path.join(DATA_DIR, name + '.json'), JSON.stringify(data, null, 2));
}

// ── Apple subscription rebind (换绑) tokens ───────────────────
// 当一份 Apple 订阅已绑在账号 A、当前账号 B 想用时，sync 返回 409 并附一个
// 一次性 rebindToken；B 用它在 /api/subscription/rebind 把订阅从 A 转到 B。
// 存储复用 email_codes 的文件模式（data/rebind_tokens.json），零新依赖。
const REBIND_TOKEN_TTL_MS = 5 * 60 * 1000; // 5 分钟

function loadRebindTokens() {
  return load('rebind_tokens') || {};
}

function saveRebindTokens(tokens) {
  save('rebind_tokens', tokens);
}

// 原账号 id 脱敏，用于客户端确认文案，不泄露完整邮箱/id。
function maskAccountId(id) {
  const s = String(id || '');
  if (s.length <= 6) return s ? s[0] + '***' : '***';
  return s.slice(0, 4) + '***' + s.slice(-2);
}

function pruneExpiredRebindTokens(tokens) {
  const now = Date.now();
  let changed = false;
  for (const key of Object.keys(tokens)) {
    if (tokens[key] && tokens[key].expiresAt <= now) {
      delete tokens[key];
      changed = true;
    }
  }
  return changed;
}

// 生成一次性换绑 token，绑定到原账号 + 这份 Apple 订阅的身份信息。
function issueRebindToken({
  boundEmailKey,
  boundUserId,
  appleOriginalTransactionId,
  entitlementKeys,
  verificationData,
  productId,
  environment,
}) {
  const tokens = loadRebindTokens();
  pruneExpiredRebindTokens(tokens);
  const token = crypto.randomBytes(24).toString('hex');
  tokens[token] = {
    boundEmailKey,
    boundUserId,
    appleOriginalTransactionId: normalizeAppleEntitlementValue(appleOriginalTransactionId),
    entitlementKeys: entitlementKeys.filter(Boolean),
    verificationData: normalizeAppleEntitlementValue(verificationData),
    productId: normalizeAppleEntitlementValue(productId),
    environment: normalizeAppleEntitlementValue(environment),
    createdAt: Date.now(),
    expiresAt: Date.now() + REBIND_TOKEN_TTL_MS,
    used: false,
  };
  saveRebindTokens(tokens);
  return token;
}

// 校验并消费 token（一次性）。返回 token 记录或 null（无效/过期/已用）。
function consumeRebindToken(token) {
  const s = normalizeAppleEntitlementValue(token);
  if (!s) return null;
  const tokens = loadRebindTokens();
  pruneExpiredRebindTokens(tokens);
  const record = tokens[s];
  if (!record) {
    saveRebindTokens(tokens);
    return null;
  }
  if (record.used || record.expiresAt <= Date.now()) {
    delete tokens[s];
    saveRebindTokens(tokens);
    return null;
  }
  record.used = true;
  saveRebindTokens(tokens);
  return record;
}

// 标记 token 成功完成换绑后删除（配合 consume 形成一次性语义）。
function deleteRebindToken(token) {
  const s = normalizeAppleEntitlementValue(token);
  if (!s) return;
  const tokens = loadRebindTokens();
  if (tokens[s]) {
    delete tokens[s];
    saveRebindTokens(tokens);
  }
}

// ── WebSocket channel management ─────────────────────────────
const channels = new Map();

function broadcast(channel, event) {
  const subs = channels.get(channel);
  if (!subs || subs.size === 0) return;
  const payload = JSON.stringify({ channel, ...event });
  subs.forEach(ws => {
    if (ws.readyState === WebSocket.OPEN) ws.send(payload);
  });
}

wss.on('connection', (ws) => {
  ws._channels = new Set();

  ws.on('message', (rawData) => {
    try {
      const msg = JSON.parse(rawData.toString());
      if (msg.action === 'subscribe' && msg.channel) {
        const ch = msg.channel;
        if (!channels.has(ch)) channels.set(ch, new Set());
        channels.get(ch).add(ws);
        ws._channels.add(ch);
        ws.send(JSON.stringify({ type: 'subscribed', channel: ch }));
      }
    } catch (_) {}
  });

  ws.on('close', () => {
    ws._channels.forEach(ch => channels.get(ch)?.delete(ws));
  });

  ws.on('error', () => {
    ws._channels.forEach(ch => channels.get(ch)?.delete(ws));
  });

  ws._pingInterval = setInterval(() => {
    if (ws.readyState === WebSocket.OPEN) ws.ping();
  }, 30000);
});

// ── Auth ─────────────────────────────────────────────────────

const INVITE_CODE = '888999';
const EMAIL_CODE_TTL_MS = 10 * 60 * 1000;
const EMAIL_CODE_RESEND_MS = 60 * 1000;
const EMAIL_CODE_MAX_ATTEMPTS = 5;
const EMAIL_CODE_DAILY_LIMIT = 20;
const EMAIL_CODE_PURPOSES = new Set(['login', 'register', 'reset_password']);

function emailCodeKey(email, purpose) {
  return `${purpose}:${normalizeEmail(email)}`;
}

function todayKey() {
  return new Date().toISOString().slice(0, 10);
}

function generateEmailCode() {
  return String(crypto.randomInt(100000, 1000000));
}

function smtpConfigured() {
  return Boolean(
    nodemailer &&
      process.env.SMTP_HOST &&
      process.env.SMTP_USER &&
      process.env.SMTP_PASS
  );
}

function emailCodeDebugEnabled() {
  if (process.env.EMAIL_CODE_DEBUG) {
    return process.env.EMAIL_CODE_DEBUG === 'true';
  }
  return process.env.NODE_ENV !== 'production';
}

function createMailTransport() {
  if (!smtpConfigured()) return null;
  const port = Number(process.env.SMTP_PORT || 465);
  const secure = process.env.SMTP_SECURE
    ? process.env.SMTP_SECURE === 'true'
    : port === 465;
  return nodemailer.createTransport({
    host: process.env.SMTP_HOST,
    port,
    secure,
    auth: {
      user: process.env.SMTP_USER,
      pass: process.env.SMTP_PASS,
    },
  });
}

function emailPurposeTitle(purpose) {
  if (purpose === 'register') return '注册验证';
  if (purpose === 'reset_password') return '重置密码';
  return '登录验证';
}

async function sendVerificationEmail(email, purpose, code) {
  const title = emailPurposeTitle(purpose);
  const from = process.env.MAIL_FROM || process.env.SMTP_USER || 'OneSay';
  const transport = createMailTransport();
  if (!transport) {
    if (!emailCodeDebugEnabled()) {
      throw new Error('SMTP is not configured');
    }
    console.log(`[EmailCode] ${title} ${normalizeEmail(email)} code: ${code}`);
    return { sent: false, debugCode: code };
  }
  await transport.sendMail({
    from,
    to: email,
    subject: `OneSay ${title}验证码`,
    text: `你的 OneSay ${title}验证码是：${code}\n\n验证码 10 分钟内有效。若非本人操作，请忽略这封邮件。`,
    html: `
      <div style="font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',sans-serif;line-height:1.6;color:#111827;">
        <h2 style="margin:0 0 16px;">OneSay ${title}</h2>
        <p>你的验证码是：</p>
        <div style="font-size:32px;font-weight:700;letter-spacing:6px;margin:18px 0;">${code}</div>
        <p>验证码 10 分钟内有效。若非本人操作，请忽略这封邮件。</p>
      </div>
    `,
  });
  return { sent: true };
}

function verifyEmailCode(email, purpose, code, options = {}) {
  const consume = options.consume !== false;
  const emailKey = normalizeEmail(email);
  const submitted = String(code || '').trim();
  if (!EMAIL_CODE_PURPOSES.has(purpose)) {
    return { ok: false, status: 400, error: 'Invalid verification purpose' };
  }
  if (!emailKey || !/^\S+@\S+\.\S+$/.test(emailKey)) {
    return { ok: false, status: 400, error: 'Invalid email' };
  }
  if (!/^\d{6}$/.test(submitted)) {
    return { ok: false, status: 400, error: 'Invalid verification code' };
  }
  const codes = load('email_codes') || {};
  const key = emailCodeKey(emailKey, purpose);
  const record = codes[key];
  if (!record) {
    return { ok: false, status: 400, error: 'Verification code not found' };
  }
  if (Date.now() > record.expiresAt) {
    delete codes[key];
    save('email_codes', codes);
    return { ok: false, status: 410, error: 'Verification code expired' };
  }
  if ((record.attempts || 0) >= EMAIL_CODE_MAX_ATTEMPTS) {
    delete codes[key];
    save('email_codes', codes);
    return { ok: false, status: 429, error: 'Too many incorrect verification attempts' };
  }
  const expected = Buffer.from(record.codeHash || '', 'hex');
  const actual = Buffer.from(hashEmailCode(emailKey, purpose, submitted), 'hex');
  const matches =
    expected.length === actual.length && crypto.timingSafeEqual(expected, actual);
  if (!matches) {
    record.attempts = (record.attempts || 0) + 1;
    codes[key] = record;
    save('email_codes', codes);
    return { ok: false, status: 400, error: 'Incorrect verification code' };
  }
  if (consume) {
    delete codes[key];
    save('email_codes', codes);
  }
  return { ok: true };
}

app.post('/api/auth/email-code/send', async (req, res) => {
  const { email, purpose } = req.body;
  const emailKey = normalizeEmail(email);
  if (!emailKey || !/^\S+@\S+\.\S+$/.test(emailKey)) {
    return res.status(400).json({ error: 'Invalid email' });
  }
  if (!EMAIL_CODE_PURPOSES.has(purpose)) {
    return res.status(400).json({ error: 'Invalid verification purpose' });
  }

  const users = load('users') || {};
  const user = users[emailKey];
  if (purpose === 'register' && user) {
    return res.status(409).json({ error: 'Email already registered' });
  }
  if ((purpose === 'login' || purpose === 'reset_password') && !user) {
    return res.status(404).json({ error: 'Account not found' });
  }

  const codes = load('email_codes') || {};
  const key = emailCodeKey(emailKey, purpose);
  const existing = codes[key];
  const now = Date.now();
  if (existing && now - existing.sentAt < EMAIL_CODE_RESEND_MS) {
    return res.status(429).json({ error: 'Verification code sent too frequently' });
  }
  const dateKey = todayKey();
  const limits = load('email_code_limits') || {};
  const limitKey = `${key}:${dateKey}`;
  const dailyCount = limits[limitKey] || 0;
  if (dailyCount >= EMAIL_CODE_DAILY_LIMIT) {
    return res.status(429).json({ error: 'Daily verification code limit reached' });
  }

  const code = generateEmailCode();
  codes[key] = {
    codeHash: hashEmailCode(emailKey, purpose, code),
    expiresAt: now + EMAIL_CODE_TTL_MS,
    sentAt: now,
    attempts: 0,
  };
  save('email_codes', codes);
  limits[limitKey] = dailyCount + 1;
  save('email_code_limits', limits);

  try {
    const result = await sendVerificationEmail(emailKey, purpose, code);
    res.json({
      ok: true,
      expiresIn: Math.floor(EMAIL_CODE_TTL_MS / 1000),
      ...(result.debugCode ? { debugCode: result.debugCode } : {}),
    });
  } catch (e) {
    delete codes[key];
    save('email_codes', codes);
    limits[limitKey] = dailyCount;
    save('email_code_limits', limits);
    console.error('[EmailCode] send failed:', e.message);
    res.status(500).json({ error: 'Failed to send verification email' });
  }
});

app.post('/api/auth/email-code/login', (req, res) => {
  const { email, code } = req.body;
  const emailKey = normalizeEmail(email);
  const users = load('users') || {};
  const user = users[emailKey];
  if (!user) return res.status(404).json({ error: 'Account not found' });

  const verified = verifyEmailCode(emailKey, 'login', code);
  if (!verified.ok) {
    return res.status(verified.status).json({ error: verified.error });
  }
  res.json({ user });
});

app.post('/api/auth/register', (req, res) => {
  const { userId, email, passwordHash, username, avatarColor, inviteCode, emailCode } = req.body;
  if (!email || !passwordHash || !username || !userId) {
    return res.status(400).json({ error: 'Missing required fields' });
  }
  const effectiveInviteCode = String(inviteCode || '').trim() || INVITE_CODE;
  if (effectiveInviteCode !== INVITE_CODE) {
    return res.status(403).json({ error: 'Invalid invite code' });
  }
  const users = load('users') || {};
  const emailKey = email.trim().toLowerCase();
  if (users[emailKey]) {
    return res.status(409).json({ error: 'Email already registered' });
  }
  const verified = verifyEmailCode(emailKey, 'register', emailCode);
  if (!verified.ok) {
    return res.status(verified.status).json({ error: verified.error });
  }
  const user = {
    id: userId, email: emailKey,
    passwordHash: hashPassword(passwordHash),
    username: username.trim(),
    avatarColor: avatarColor || 0xFF5E5CE6,
    isPremium: false,
    subscriptionType: null,
    subscriptionExpiry: 0,
    purchaseToken: null,
    createdAt: new Date().toISOString(),
  };
  users[emailKey] = user;
  save('users', users);
  res.status(201).json({ user });
});

app.post('/api/auth/login', (req, res) => {
  const { email, passwordHash } = req.body;
  if (!email || !passwordHash) {
    return res.status(400).json({ error: 'Missing email or password' });
  }
  const users = load('users') || {};
  const emailKey = email.trim().toLowerCase();
  const user  = users[emailKey];
  if (!user) return res.status(404).json({ error: 'Account not found' });

  const hashedInput = hashPassword(passwordHash);
  if (user.passwordHash !== hashedInput) {
    if (user.passwordHash === passwordHash) {
      user.passwordHash = hashedInput;
      users[emailKey] = user;
      save('users', users);
    } else {
      return res.status(401).json({ error: 'Incorrect password' });
    }
  }
  res.json({ user });
});

app.post('/api/auth/password/reset', (req, res) => {
  const { email, code, newPasswordHash } = req.body;
  if (!email || !code || !newPasswordHash) {
    return res.status(400).json({ error: 'Missing required fields' });
  }
  const users = load('users') || {};
  const emailKey = normalizeEmail(email);
  const user = users[emailKey];
  if (!user) return res.status(404).json({ error: 'Account not found' });

  const verified = verifyEmailCode(emailKey, 'reset_password', code);
  if (!verified.ok) {
    return res.status(verified.status).json({ error: verified.error });
  }

  user.passwordHash = hashPassword(newPasswordHash);
  users[emailKey] = user;
  save('users', users);
  res.json({ user });
});

app.post('/api/auth/google', (req, res) => {
  const { googleId, email, name, photo } = req.body;
  if (!googleId || !email) {
    return res.status(400).json({ error: 'Missing googleId or email' });
  }
  const users = load('users') || {};
  let user = Object.values(users).find(u => u.googleId === googleId);

  if (user) {
    user.googleId = googleId;
    if (name) user.username = name;
    if (photo) user.photo = photo;
    users[user.email] = user;
    save('users', users);
    return res.json({ user, isNew: false });
  }

  const emailKey = email.trim().toLowerCase();
  const avatarColors = [0xFF5E5CE6, 0xFFFF453A, 0xFFFF9F0A, 0xFF30D158, 0xFF0A84FF, 0xFFBF5AF2];
  const avatarColor = avatarColors[Math.abs(googleId.split('').reduce((a, c) => ((a << 5) - a + c.charCodeAt(0)), 0)) % avatarColors.length];
  const newUser = {
    id: 'g_' + googleId.substring(0, 16),
    email: emailKey,
    googleId,
    username: name || emailKey.split('@')[0],
    avatarColor,
    photo: photo || '',
    isPremium: false,
    subscriptionType: null,
    subscriptionExpiry: 0,
    purchaseToken: null,
    createdAt: new Date().toISOString(),
  };
  users[emailKey] = newUser;
  save('users', users);
  res.status(201).json({ user: newUser, isNew: true });
});

app.post('/api/auth/apple', (req, res) => {
  const { appleId, email, name } = req.body;
  if (!appleId || !email) {
    return res.status(400).json({ error: 'Missing appleId or email' });
  }

  const users = load('users') || {};
  const emailKey = email.trim().toLowerCase();
  let user = Object.values(users).find(u => u.appleId === appleId);

  if (user) {
    user.appleId = appleId;
    if (name) user.username = name;
    if (!user.email) user.email = emailKey;
    users[user.email] = user;
    save('users', users);
    return res.json({ user, isNew: false });
  }

  user = users[emailKey];
  if (user) {
    user.appleId = appleId;
    if (name) user.username = user.username || name;
    users[emailKey] = user;
    save('users', users);
    return res.json({ user, isNew: false });
  }

  const avatarColors = [0xFF5E5CE6, 0xFFFF453A, 0xFFFF9F0A, 0xFF30D158, 0xFF0A84FF, 0xFFBF5AF2];
  const avatarColor = avatarColors[Math.abs(appleId.split('').reduce((a, c) => ((a << 5) - a + c.charCodeAt(0)), 0)) % avatarColors.length];
  const newUser = {
    id: 'a_' + appleId.substring(0, 16),
    email: emailKey,
    appleId,
    username: name || emailKey.split('@')[0],
    avatarColor,
    isPremium: false,
    subscriptionType: null,
    subscriptionExpiry: 0,
    purchaseToken: null,
    createdAt: new Date().toISOString(),
  };
  users[emailKey] = newUser;
  save('users', users);
  res.status(201).json({ user: newUser, isNew: true });
});

// ── Groups ───────────────────────────────────────────────────

app.post('/api/groups/register', (req, res) => {
  const { id, name, color, initial, joinCode, passwordHash, maxMembers, ownerId, ownerName } = req.body;
  if (!id || !name || !joinCode || !ownerId) {
    return res.status(400).json({ error: 'Missing required fields' });
  }
  const groups = load('group_registry') || {};
  groups[joinCode.toUpperCase()] = {
    id, name, color, initial,
    joinCode: joinCode.toUpperCase(),
    passwordHash: passwordHash || '',
    maxMembers: maxMembers || 10,
    ownerId, ownerName: ownerName || '',
    memberIds: [ownerId],
    membersCanCreate: false,
    createdAt: new Date().toISOString(),
  };
  save('group_registry', groups);
  res.status(201).json({ ok: true });
});

app.post('/api/groups/join', (req, res) => {
  const { joinCode, groupPassword, userId, userName } = req.body;
  if (!joinCode || !userId) {
    return res.status(400).json({ error: 'Missing joinCode or userId' });
  }
  const groups = load('group_registry') || {};
  const key   = joinCode.trim().toUpperCase();
  const group = groups[key];
  if (!group) return res.status(404).json({ error: 'Group not found. Check the join code.' });
  if (group.passwordHash && group.passwordHash.length > 0) {
    if (!groupPassword || groupPassword.trim() === '') {
      return res.status(403).json({ error: 'This group requires a password.' });
    }
    if (group.passwordHash !== groupPassword) {
      return res.status(403).json({ error: 'Incorrect password.' });
    }
  }
  if (group.memberIds.length >= group.maxMembers && !group.memberIds.includes(userId)) {
    return res.status(400).json({ error: `Group is full (${group.maxMembers} members max).` });
  }
  if (!group.memberIds.includes(userId)) {
    group.memberIds.push(userId);
    groups[key] = group;
    save('group_registry', groups);
  }
  res.json({ group });
});

app.get('/api/groups/user/:userId', (req, res) => {
  const groups = load('group_registry') || {};
  const userId = req.params.userId;
  const result = Object.values(groups).filter(g =>
    g.ownerId === userId || (g.memberIds && g.memberIds.includes(userId))
  );
  res.json(result);
});

app.delete('/api/groups/:joinCode/members/:userId', (req, res) => {
  const groups = load('group_registry') || {};
  const key   = req.params.joinCode.toUpperCase();
  const group = groups[key];
  if (!group) return res.status(404).json({ error: 'Group not found' });
  group.memberIds = (group.memberIds || []).filter(id => id !== req.params.userId);
  groups[key] = group;
  save('group_registry', groups);
  res.json({ ok: true });
});

// ── Group Messages ───────────────────────────────────────────

app.get('/api/groups/:gid/messages', (req, res) => {
  const data  = load('messages_' + req.params.gid) || {};
  const since = req.query.since ? new Date(req.query.since) : null;
  const list  = Object.values(data);
  const filtered = since ? list.filter(m => new Date(m.createdAt) > since) : list;
  res.json(filtered);
});

app.post('/api/groups/:gid/messages', (req, res) => {
  const data = load('messages_' + req.params.gid) || {};
  const msg  = { ...req.body, createdAt: req.body.createdAt || new Date().toISOString() };
  data[msg.id] = msg;
  save('messages_' + req.params.gid, data);
  broadcast(req.params.gid, { type: 'new_message', data: msg });
  res.status(201).json({ ok: true });
});

// ── Group Tasks ──────────────────────────────────────────────

app.get('/api/groups/:gid/tasks', (req, res) => {
  const data  = load('tasks_' + req.params.gid) || {};
  const since = req.query.since ? new Date(req.query.since) : null;
  const list  = Object.values(data);
  const filtered = since ? list.filter(t => new Date(t.createdAt) > since) : list;
  res.json(filtered);
});

app.post('/api/groups/:gid/tasks', (req, res) => {
  const data = load('tasks_' + req.params.gid) || {};
  const task = { ...req.body, createdAt: req.body.createdAt || new Date().toISOString() };
  data[task.id] = task;
  save('tasks_' + req.params.gid, data);
  broadcast(req.params.gid, { type: 'new_task', data: task });
  res.status(201).json({ ok: true });
});

app.delete('/api/groups/:gid/tasks/:tid', (req, res) => {
  const data = load('tasks_' + req.params.gid) || {};
  if (!data[req.params.tid]) return res.status(404).json({ error: 'Task not found' });
  delete data[req.params.tid];
  save('tasks_' + req.params.gid, data);
  broadcast(req.params.gid, { type: 'delete_task', taskId: req.params.tid });
  res.status(200).json({ ok: true });
});

// ── Group Settings ───────────────────────────────────────────

app.put('/api/groups/:gid/settings', (req, res) => {
  const gid = req.params.gid;
  const settings = load('group_settings') || {};
  settings[gid] = { ...(settings[gid] || {}), ...req.body };
  save('group_settings', settings);

  if (req.body.membersCanCreateTasks !== undefined) {
    const groups = load('group_registry') || {};
    const key = Object.keys(groups).find(k => groups[k].id === gid);
    if (key) {
      groups[key].membersCanCreate = req.body.membersCanCreateTasks === true;
      save('group_registry', groups);
      broadcast(gid, { type: 'settings_updated', membersCanCreate: groups[key].membersCanCreate });
    }
  }
  res.json({ ok: true });
});

app.get('/api/groups/:gid/settings', (req, res) => {
  const settings = load('group_settings') || {};
  const groups   = load('group_registry') || {};
  const s = settings[req.params.gid] || {};
  const key = Object.keys(groups).find(k => groups[k].id === req.params.gid);
  const membersCanCreate = key ? (groups[key].membersCanCreate === true) : (s.membersCanCreateTasks === true);
  res.json({ membersCanCreate });
});

app.get('/api/groups/:gid/permissions', (req, res) => {
  const data     = load('group_settings') || {};
  const groups   = load('group_registry') || {};
  const settings = data[req.params.gid] || {};
  const key = Object.keys(groups).find(k => groups[k].id === req.params.gid);
  const ownerId  = key ? groups[key].ownerId : (settings.ownerId || '');
  const membersCanCreate = key ? (groups[key].membersCanCreate === true) : (settings.membersCanCreateTasks === true);
  const canCreate = req.query.userId === ownerId || membersCanCreate;
  res.json({ canCreateTask: canCreate });
});

// ── Voice Quota ──────────────────────────────────────────────

app.get('/api/voice/can-use', async (req, res) => {
  const authHeader = req.headers.authorization || '';
  const userId = authHeader.replace('Bearer ', '').trim();
  if (!userId) return res.status(401).json({ error: 'Unauthorized' });

  const users = load('users') || {};
  const userEntry = Object.entries(users).find(([, candidate]) => candidate.id === userId);
  let user = userEntry && userEntry[1];
  if (userEntry && isApplePlatformUser(user)) {
    if (!isAppleSubscriptionUser(user)) {
      user.isPremium = false;
      save('users', users);
    }
    const nowSec = Math.floor(Date.now() / 1000);
    if (isAppleSubscriptionUser(user) && (user.subscriptionExpiry || 0) <= nowSec + 60) {
      const verified = await refreshAppleSubscriptionUser(user);
      if (verified) save('users', users);
      if (!verified && !hasAuthoritativeAppleVerification(user)) {
        user.isPremium = false;
        save('users', users);
      }
      user = users[userEntry[0]];
    }
  }
  const nowSec = Math.floor(Date.now() / 1000);
  const isPremium = user && user.isPremium === true && (user.subscriptionExpiry || 0) > nowSec;

  const usage = loadMonthlyUsage(userId);
  const count = isPremium ? 0 : (usage.count || 0);
  const limit = isPremium ? 9999 : FREE_MONTHLY_LIMIT;
  res.json({ canUse: isPremium || count < limit, isPremium, count, limit });
});

app.post('/api/voice/record', async (req, res) => {
  const authHeader = req.headers.authorization || '';
  const userId = authHeader.replace('Bearer ', '').trim();
  if (!userId) return res.status(401).json({ error: 'Unauthorized' });

  const users = load('users') || {};
  const userEntry = Object.entries(users).find(([, candidate]) => candidate.id === userId);
  let user = userEntry && userEntry[1];
  if (userEntry && isApplePlatformUser(user)) {
    if (!isAppleSubscriptionUser(user)) {
      user.isPremium = false;
      save('users', users);
    }
    const nowSec = Math.floor(Date.now() / 1000);
    if (isAppleSubscriptionUser(user) && (user.subscriptionExpiry || 0) <= nowSec + 60) {
      const verified = await refreshAppleSubscriptionUser(user);
      if (verified) save('users', users);
      if (!verified && !hasAuthoritativeAppleVerification(user)) {
        user.isPremium = false;
        save('users', users);
      }
      user = users[userEntry[0]];
    }
  }
  const nowSec = Math.floor(Date.now() / 1000);
  const isPremium = user && user.isPremium === true && (user.subscriptionExpiry || 0) > nowSec;

  if (!isPremium) {
    const usage = loadMonthlyUsage(userId);
    if ((usage.count || 0) >= FREE_MONTHLY_LIMIT) {
      return res.status(403).json({
        error: 'Monthly limit reached',
        count: usage.count || 0,
        limit: FREE_MONTHLY_LIMIT,
      });
    }
    usage.count = (usage.count || 0) + 1;
    saveMonthlyUsage(userId, usage);
  }

  res.json({ ok: true });
});

// ── Subscription ──────────────────────────────────────────────

// App Store Server Notifications V2 endpoint. The notification payload is
// decoded only to locate the subscription; entitlement changes are applied
// exclusively after an authoritative App Store Server API lookup succeeds.
app.post('/api/subscription/apple/notifications', async (req, res) => {
  const signedPayload = normalizeAppleEntitlementValue(req.body && req.body.signedPayload);
  const notification = parseAppleSignedTransaction(signedPayload);
  if (!notification) {
    return res.status(400).json({ error: 'Invalid signedPayload.' });
  }

  // Apple's TEST notification intentionally carries no transaction.
  if (notification.notificationType === 'TEST') {
    return res.json({ ok: true, test: true });
  }

  const notificationData = notification.data || {};
  const transactionPayload = parseAppleSignedTransaction(
    notificationData.signedTransactionInfo,
  );
  const originalTransactionId = normalizeAppleEntitlementValue(
    transactionPayload && transactionPayload.originalTransactionId,
  );
  const productId = normalizeAppleEntitlementValue(
    transactionPayload && transactionPayload.productId,
  );
  const environment =
    normalizeAppleEntitlementValue(transactionPayload && transactionPayload.environment) ||
    normalizeAppleEntitlementValue(notificationData.environment);

  if (!originalTransactionId || !APPLE_SUBSCRIPTION_PRODUCT_IDS.has(productId)) {
    return res.status(400).json({ error: 'Missing or unsupported Apple transaction.' });
  }

  const users = load('users') || {};
  const owner = findAppleEntitlementOwner(users, [
    originalTransactionId,
    normalizeAppleEntitlementValue(transactionPayload && transactionPayload.transactionId),
  ]);
  if (!owner) {
    // The transaction has not been linked to an app account yet. A later
    // purchase/restore sync will establish ownership and query Apple again.
    return res.json({ ok: true, matched: false });
  }

  const verified = await verifyAppleSubscription(
    originalTransactionId,
    environment,
    productId,
  );
  if (!verified) {
    // A non-2xx response asks Apple to retry the notification later.
    return res.status(503).json({ error: 'Apple verification unavailable.' });
  }

  applyAppleVerificationToUser(owner.user, verified);
  owner.user.appleEnvironment = environment || owner.user.appleEnvironment || null;
  save('users', users);
  return res.json({
    ok: true,
    matched: true,
    isPremium: owner.user.isPremium === true,
    subscriptionExpiry: owner.user.subscriptionExpiry || 0,
  });
});

app.patch('/api/subscription/sync', async (req, res) => {
  const authHeader = req.headers.authorization || '';
  const userId = authHeader.replace('Bearer ', '').trim();
  if (!userId) return res.status(401).json({ error: 'Unauthorized' });

  const users = load('users') || {};
  const user = Object.values(users).find(u => u.id === userId);
  if (!user) return res.status(404).json({ error: 'User not found' });

  const {
    isPremium,
    subscriptionType,
    purchaseToken,
    platform,
    productId,
    purchaseId,
    verificationData,
    appleOriginalTransactionId,
  } = req.body;
  const emailKey = user.email;

  if (isPremium === true && purchaseToken) {
    const verified = await verifyGooglePlaySubscription(purchaseToken);
    if (!verified || !verified.isEntitlementActive) {
      return res.status(403).json({ error: 'Invalid purchase token. Subscription could not be verified.' });
    }
    const googleExpirySec = Math.floor(verified.expiryMs / 1000);
    const nowSec = Math.floor(Date.now() / 1000);
    if (googleExpirySec <= nowSec) {
      return res.status(403).json({ error: 'Subscription has expired.' });
    }
    users[emailKey] = {
      ...user,
      isPremium: true,
      subscriptionType: subscriptionType || user.subscriptionType || null,
      subscriptionExpiry: googleExpirySec,
      purchaseToken,
      purchasePlatform: 'android',
      updatedAt: new Date().toISOString(),
    };
  } else if (isPremium === true && platform === 'ios') {
    const appleTransactionPayload = parseAppleSignedTransaction(verificationData);
    const payloadProductId = normalizeAppleEntitlementValue(appleTransactionPayload?.productId);
    const effectiveProductId = payloadProductId || normalizeAppleEntitlementValue(productId);
    if (!APPLE_SUBSCRIPTION_PRODUCT_IDS.has(effectiveProductId)) {
      return res.status(403).json({
        code: 'APPLE_SUBSCRIPTION_PRODUCT_MISMATCH',
        error: 'Apple subscription product does not match this app.',
      });
    }
    const entitlementKeys = appleEntitlementKeysFromPayload({
      appleOriginalTransactionId,
      purchaseId,
      verificationData,
      transactionPayload: appleTransactionPayload,
    });
    const receiptHash = appleReceiptHash(verificationData);
    const normalizedOriginalTransactionId =
      normalizeAppleEntitlementValue(appleTransactionPayload?.originalTransactionId) ||
      normalizeAppleEntitlementValue(appleOriginalTransactionId);
    const normalizedTransactionId = normalizeAppleEntitlementValue(appleTransactionPayload?.transactionId);
    const normalizedPurchaseId =
      normalizeAppleEntitlementValue(purchaseId) || normalizedTransactionId;
    const transactionKey =
      normalizedOriginalTransactionId || normalizedPurchaseId || receiptHash;
    const environment = normalizeAppleEntitlementValue(appleTransactionPayload?.environment);

    const entitlementOwner = findAppleEntitlementOwner(users, entitlementKeys);
    if (entitlementKeys.length === 0) {
      return res.status(403).json({
        code: 'APPLE_SUBSCRIPTION_MISSING_TRANSACTION',
        error: 'Missing Apple transaction identity.',
      });
    }
    if (entitlementOwner && entitlementOwner.user.id !== userId) {
      // 这份 Apple 订阅已绑在别的账号：签发一次性换绑 token，让当前账号
      // 可在确认后把它从原账号转移到自己（见 /api/subscription/rebind）。
      const rebindToken = issueRebindToken({
        boundEmailKey: entitlementOwner.emailKey,
        boundUserId: entitlementOwner.user.id,
        appleOriginalTransactionId: normalizedOriginalTransactionId,
        entitlementKeys,
        verificationData,
        productId: effectiveProductId,
        environment,
      });
      return res.status(409).json({
        code: 'APPLE_SUBSCRIPTION_BOUND_TO_OTHER_ACCOUNT',
        error: 'This Apple subscription is already linked to another OneSay account.',
        boundAccountId: maskAccountId(entitlementOwner.user.id),
        rebindToken,
        rebindExpiresIn: Math.floor(REBIND_TOKEN_TTL_MS / 1000),
      });
    }

    const appleVerified = normalizedOriginalTransactionId
      ? await verifyAppleSubscription(normalizedOriginalTransactionId, environment, effectiveProductId)
      : null;

    let expirySec;
    let appleVerificationStatus = null;
    let verifiedProductId = effectiveProductId;
    if (appleVerified) {
      const nowSec = Math.floor(Date.now() / 1000);
      if (!appleVerified.isActive || appleVerified.expirySec <= nowSec) {
        return res.status(403).json({
          code: 'APPLE_SUBSCRIPTION_EXPIRED',
          error: 'Subscription has expired.',
        });
      }
      expirySec = appleVerified.expirySec;
      appleVerificationStatus = appleVerified.status;
      verifiedProductId = appleVerified.productId || effectiveProductId;
      const verifiedAppAccountToken = normalizeAppleEntitlementValue(
        appleVerified.appAccountToken,
      );
      const expectedAppAccountToken = appleAppAccountTokenForUserId(userId);
      if (
        verifiedAppAccountToken &&
        verifiedAppAccountToken !== expectedAppAccountToken &&
        (!entitlementOwner || entitlementOwner.user.id !== userId)
      ) {
        return res.status(403).json({
          code: 'APPLE_SUBSCRIPTION_ACCOUNT_MISMATCH',
          error: 'Apple subscription belongs to a different app account.',
        });
      }
    } else {
      // The JWS payload above is useful for locating the Apple transaction,
      // but this server does not treat a merely decoded (unverified) payload
      // as proof of entitlement. Fail closed until Apple can confirm it.
      return res.status(503).json({
        code: 'APPLE_SUBSCRIPTION_CANNOT_VERIFY',
        error: 'Apple subscription verification is temporarily unavailable.',
      });
    }

    users[emailKey] = {
      ...user,
      isPremium: true,
      subscriptionType:
        appleSubscriptionTypeFromProductId(verifiedProductId) ||
        subscriptionType ||
        user.subscriptionType ||
        null,
      subscriptionExpiry: expirySec,
      purchaseToken: user.purchaseToken || null,
      purchasePlatform: 'ios',
      productId: verifiedProductId,
      purchaseId: normalizedPurchaseId || user.purchaseId || null,
      appleOriginalTransactionId:
        normalizedOriginalTransactionId || user.appleOriginalTransactionId || null,
      appleTransactionId: normalizedTransactionId || user.appleTransactionId || null,
      appleTransactionKey: transactionKey || user.appleTransactionKey || null,
      appleReceiptHash: receiptHash || user.appleReceiptHash || null,
      appAccountToken:
        normalizeAppleEntitlementValue(appleVerified.appAccountToken) ||
        user.appAccountToken ||
        null,
      appleReceiptData: verificationData || user.appleReceiptData || null,
      appleEnvironment:
        appleVerified.environment || environment || user.appleEnvironment || null,
      appleLastVerifiedAt: Date.now(),
      appleLastVerificationStatus: appleVerificationStatus,
      appleLastVerificationError: null,
      updatedAt: new Date().toISOString(),
    };
  } else {
    users[emailKey] = {
      ...user,
      isPremium: false,
      subscriptionType: null,
      subscriptionExpiry: 0,
      purchaseToken: user.purchaseToken,
    };
  }

  save('users', users);
  res.json({
    ok: true,
    isPremium: users[emailKey].isPremium === true,
    subscriptionType: users[emailKey].subscriptionType || null,
    subscriptionExpiry: users[emailKey].subscriptionExpiry || 0,
  });
});

// 把一份已绑在账号 A 的 Apple 订阅转移到当前账号 B（换绑）。
// 流程：sync 撞 409 时签发一次性 rebindToken，B 确认后用本接口转移。
app.post('/api/subscription/rebind', async (req, res) => {
  const authHeader = req.headers.authorization || '';
  const userId = authHeader.replace('Bearer ', '').trim();
  if (!userId) return res.status(401).json({ error: 'Unauthorized' });

  const users = load('users') || {};
  const currentUser = Object.values(users).find(u => u.id === userId);
  if (!currentUser) return res.status(404).json({ error: 'User not found' });
  const currentEmailKey = currentUser.email;

  const record = consumeRebindToken(req.body && req.body.rebindToken);
  if (!record) {
    return res.status(410).json({
      code: 'REBIND_TOKEN_INVALID',
      error: 'The transfer link is invalid or expired. Please retry the purchase.',
    });
  }
  const originalTransactionId = record.appleOriginalTransactionId;
  if (!originalTransactionId) {
    deleteRebindToken(req.body.rebindToken);
    return res.status(400).json({ error: 'Invalid rebind record.' });
  }

  // 守底线：换绑前必须确认订阅确实处于有效期内。过期订阅不允许转移。
  // 行为与 sync 保持一致：必须用真实 Apple App Store Server API 验证。
  const appleVerified = await verifyAppleSubscription(
    originalTransactionId,
    record.environment,
    record.productId,
  );
  let expirySec;
  let verifiedProductId = record.productId;
  if (appleVerified) {
    const nowSec = Math.floor(Date.now() / 1000);
    if (!appleVerified.isActive || appleVerified.expirySec <= nowSec) {
      deleteRebindToken(req.body.rebindToken);
      return res.status(403).json({
        code: 'APPLE_SUBSCRIPTION_EXPIRED',
        error: 'Subscription has expired.',
      });
    }
    expirySec = appleVerified.expirySec;
    verifiedProductId = appleVerified.productId || record.productId;
  } else {
    deleteRebindToken(req.body.rebindToken);
    return res.status(503).json({
      code: 'APPLE_SUBSCRIPTION_CANNOT_VERIFY',
      error: 'Apple subscription verification is temporarily unavailable.',
    });
  }

  // 1) 清空原账号 A 的 Apple 绑定字段并降级（保留身份/邮箱/purchaseToken）。
  const aRecord = users[record.boundEmailKey];
  if (aRecord) {
    users[record.boundEmailKey] = {
      ...aRecord,
      isPremium: false,
      subscriptionType: null,
      subscriptionExpiry: 0,
      appleOriginalTransactionId: null,
      appleTransactionId: null,
      appleTransactionKey: null,
      appleReceiptHash: null,
      appleReceiptData: null,
      appleEnvironment: null,
      appAccountToken: null,
      purchaseId: null,
      purchasePlatform: null,
      productId: null,
      appleLastVerifiedAt: null,
      appleLastVerificationStatus: null,
      appleLastVerificationError: null,
      updatedAt: new Date().toISOString(),
    };
  }

  // 2) 把验证后的会员态写入当前账号 B（字段集与 sync 成功分支一致）。
  users[currentEmailKey] = {
    ...currentUser,
    isPremium: true,
    subscriptionType:
      appleSubscriptionTypeFromProductId(verifiedProductId) || currentUser.subscriptionType || null,
    subscriptionExpiry: expirySec,
    purchaseToken: currentUser.purchaseToken || null,
    purchasePlatform: 'ios',
    productId: verifiedProductId,
    purchaseId: null,
    appleOriginalTransactionId: originalTransactionId,
    appleTransactionId: null,
    appleTransactionKey: originalTransactionId,
    appleReceiptHash: appleReceiptHash(record.verificationData),
    appleReceiptData: record.verificationData || null,
    appleEnvironment: appleVerified.environment || record.environment || null,
    appAccountToken:
      normalizeAppleEntitlementValue(appleVerified.appAccountToken) || null,
    appleLastVerifiedAt: Date.now(),
    appleLastVerificationStatus: appleVerified ? appleVerified.status : null,
    appleLastVerificationError: null,
    updatedAt: new Date().toISOString(),
  };

  deleteRebindToken(req.body.rebindToken);
  save('users', users);

  console.log(
    `[Rebind] Apple subscription ${originalTransactionId} transferred from ` +
    `${maskAccountId(record.boundUserId)} to ${maskAccountId(userId)}.`,
  );

  res.json({
    ok: true,
    isPremium: true,
    subscriptionType: users[currentEmailKey].subscriptionType || null,
    subscriptionExpiry: users[currentEmailKey].subscriptionExpiry || 0,
  });
});

app.get('/api/subscription/status', async (req, res) => {
  const authHeader = req.headers.authorization || '';
  const userId = authHeader.replace('Bearer ', '').trim();
  if (!userId) return res.status(401).json({ error: 'Unauthorized' });

  const users = load('users') || {};
  const userEntry = Object.entries(users).find(([, candidate]) => candidate.id === userId);
  if (!userEntry) return res.status(404).json({ error: 'User not found' });
  const [, user] = userEntry;
  if (isApplePlatformUser(user)) {
    const verified = isAppleSubscriptionUser(user)
      ? await refreshAppleSubscriptionUser(user)
      : null;
    if (verified) {
      save('users', users);
    } else if (!hasAuthoritativeAppleVerification(user)) {
      user.isPremium = false;
      user.appleLastVerificationError = isAppleSubscriptionUser(user)
        ? 'authoritative_verification_required'
        : 'missing_transaction_identity';
      user.updatedAt = new Date().toISOString();
      save('users', users);
    }
  }

  const nowSec = Math.floor(Date.now() / 1000);
  const isPremium = user.isPremium === true && (user.subscriptionExpiry || 0) > nowSec;

  res.json({
    isPremium,
    subscriptionType: isPremium ? (user.subscriptionType || null) : null,
    subscriptionExpiry: user.subscriptionExpiry || 0,
  });
});

// ═══════════════════════════════════════════════════════════════════
// ── EXPENSE / BILLING API ──────────────────────────────────────
// ═══════════════════════════════════════════════════════════════════

// GET /api/expenses - list expenses for a user
app.get('/api/expenses', (req, res) => {
  const authHeader = req.headers.authorization || '';
  const userId = authHeader.replace('Bearer ', '').trim();
  if (!userId) return res.status(401).json({ error: 'Unauthorized' });

  const all = load('expenses') || {};
  const list = Object.values(all)
    .filter(e => e.userId === userId)
    .sort((a, b) => (b.createdAt || '').localeCompare(a.createdAt || ''));

  res.json(list);
});

// POST /api/expenses - create a new expense record
app.post('/api/expenses', (req, res) => {
  const authHeader = req.headers.authorization || '';
  const userId = authHeader.replace('Bearer ', '').trim();
  if (!userId) return res.status(401).json({ error: 'Unauthorized' });

  const {
    id, amount, currency, category, description,
    expenseDate, assetName, assetValue, isAsset, notes, tags
  } = req.body;

  if (!id || amount == null) {
    return res.status(400).json({ error: 'Missing required fields: id, amount' });
  }

  const all = load('expenses') || {};
  const expense = {
    id: String(id),
    userId,
    amount: parseFloat(amount),
    currency: currency || 'CNY',
    category: category || 'other',
    description: description || '',
    expenseDate: expenseDate || new Date().toISOString().slice(0, 10),
    assetName: assetName || null,
    assetValue: assetValue != null ? parseFloat(assetValue) : null,
    isAsset: isAsset === true,
    notes: notes || '',
    tags: Array.isArray(tags) ? tags : [],
    createdAt: new Date().toISOString(),
  };

  all[id] = expense;
  save('expenses', all);
  res.status(201).json({ ok: true, expense });
});

// PUT /api/expenses/:id - update an expense record
app.put('/api/expenses/:id', (req, res) => {
  const authHeader = req.headers.authorization || '';
  const userId = authHeader.replace('Bearer ', '').trim();
  if (!userId) return res.status(401).json({ error: 'Unauthorized' });

  const all = load('expenses') || {};
  const expense = all[req.params.id];

  if (!expense) return res.status(404).json({ error: 'Expense not found' });
  if (expense.userId !== userId) return res.status(403).json({ error: 'Forbidden' });

  const { amount, currency, category, description, expenseDate, assetName, assetValue, isAsset, notes, tags } = req.body;

  if (amount != null) expense.amount = parseFloat(amount);
  if (currency != null) expense.currency = currency;
  if (category != null) expense.category = category;
  if (description != null) expense.description = description;
  if (expenseDate != null) expense.expenseDate = expenseDate;
  if (assetName != null) expense.assetName = assetName;
  if (assetValue != null) expense.assetValue = parseFloat(assetValue);
  if (isAsset != null) expense.isAsset = isAsset;
  if (notes != null) expense.notes = notes;
  if (Array.isArray(tags)) expense.tags = tags;

  expense.updatedAt = new Date().toISOString();
  all[expense.id] = expense;
  save('expenses', all);
  res.json({ ok: true, expense });
});

// DELETE /api/expenses/:id
app.delete('/api/expenses/:id', (req, res) => {
  const authHeader = req.headers.authorization || '';
  const userId = authHeader.replace('Bearer ', '').trim();
  if (!userId) return res.status(401).json({ error: 'Unauthorized' });

  const all = load('expenses') || {};
  const expense = all[req.params.id];

  if (!expense) return res.status(404).json({ error: 'Expense not found' });
  if (expense.userId !== userId) return res.status(403).json({ error: 'Forbidden' });

  delete all[req.params.id];
  save('expenses', all);
  res.json({ ok: true });
});

// GET /api/expenses/stats - monthly/category stats
app.get('/api/expenses/stats', (req, res) => {
  const authHeader = req.headers.authorization || '';
  const userId = authHeader.replace('Bearer ', '').trim();
  if (!userId) return res.status(401).json({ error: 'Unauthorized' });

  const month = req.query.month; // format: "2026-05"
  const all = load('expenses') || {};
  const list = Object.values(all).filter(e => {
    if (e.userId !== userId) return false;
    if (!month) return true;
    return e.expenseDate && e.expenseDate.startsWith(month);
  });

  const totalExpense = list
    .filter(e => !e.isAsset)
    .reduce((sum, e) => sum + e.amount, 0);

  const totalAsset = list
    .filter(e => e.isAsset)
    .reduce((sum, e) => sum + (e.assetValue || 0), 0);

  const byCategory = {};
  for (const e of list.filter(e => !e.isAsset)) {
    byCategory[e.category] = (byCategory[e.category] || 0) + e.amount;
  }

  res.json({
    totalExpense,
    totalAsset,
    count: list.length,
    byCategory,
  });
});

// GET /api/expenses/categories - available categories
app.get('/api/expenses/categories', (req, res) => {
  const categories = [
    { id: 'food',       name: 'Food & Dining',     icon: 'restaurant',   color: 0xFFFF9500 },
    { id: 'transport',   name: 'Transportation',   icon: 'directions_car', color: 0xFF007AFF },
    { id: 'shopping',    name: 'Shopping',          icon: 'shopping_bag', color: 0xFFFF2D55 },
    { id: 'housing',     name: 'Housing',           icon: 'home',         color: 0xFF34C759 },
    { id: 'entertain',   name: 'Entertainment',    icon: 'movie',        color: 0xFFAF52DE },
    { id: 'health',      name: 'Health',            icon: 'favorite',     color: 0xFFFF3B30 },
    { id: 'education',   name: 'Education',         icon: 'school',       color: 0xFF5856D6 },
    { id: 'travel',      name: 'Travel',            icon: 'flight',       color: 0xFF00C7BE },
    { id: 'utilities',   name: 'Utilities',         icon: 'bolt',         color: 0xFFFFCC00 },
    { id: 'salary',      name: 'Salary/Income',     icon: 'account_balance_wallet', color: 0xFF30D158 },
    { id: 'investment',  name: 'Investment',        icon: 'trending_up',  color: 0xFF0A84FF },
    { id: 'other',       name: 'Other',            icon: 'more_horiz',   color: 0xFF8E8E93 },
  ];
  res.json(categories);
});

// GET /api/journals - list all journals for user
app.get('/api/journals', (req, res) => {
  const authHeader = req.headers.authorization || '';
  const userId = authHeader.replace('Bearer ', '').trim();
  if (!userId) return res.status(401).json({ error: 'Unauthorized' });

  const all = load('journals') || {};
  const list = Object.values(all)
    .filter(j => j.userId === userId)
    .sort((a, b) => (b.createdAt || '').localeCompare(a.createdAt || ''));

  res.json(list);
});

// POST /api/journals - create a new journal entry
app.post('/api/journals', (req, res) => {
  const authHeader = req.headers.authorization || '';
  const userId = authHeader.replace('Bearer ', '').trim();
  if (!userId) return res.status(401).json({ error: 'Unauthorized' });

  const { id, content, journalDate, mood, attachments } = req.body;

  if (!id || !content) {
    return res.status(400).json({ error: 'Missing required fields: id, content' });
  }

  const all = load('journals') || {};
  const journal = {
    id: String(id),
    userId,
    content: String(content),
    mood: mood || null,
    attachments: attachments || '[]',
    journalDate: journalDate || new Date().toISOString().slice(0, 10),
    createdAt: new Date().toISOString(),
  };

  all[id] = journal;
  save('journals', all);
  res.status(201).json({ ok: true, journal });
});

// DELETE /api/journals/:id
app.delete('/api/journals/:id', (req, res) => {
  const authHeader = req.headers.authorization || '';
  const userId = authHeader.replace('Bearer ', '').trim();
  if (!userId) return res.status(401).json({ error: 'Unauthorized' });

  const all = load('journals') || {};
  const journal = all[req.params.id];

  if (!journal) return res.status(404).json({ error: 'Journal not found' });
  if (journal.userId !== userId) return res.status(403).json({ error: 'Forbidden' });

  delete all[req.params.id];
  save('journals', all);
  res.json({ ok: true });
});

// ── Health ───────────────────────────────────────────────────

app.get('/health', (req, res) => res.json({
  status: 'ok',
  uptime: process.uptime(),
  wsClients: wss.clients.size,
  membershipRevision: 'apple-authoritative-v2',
  appleSubscriptionVerificationConfigured: Boolean(
    process.env.APPLE_ISSUER_ID &&
    process.env.APPLE_KEY_ID &&
    process.env.APPLE_BUNDLE_ID &&
    process.env.APPLE_PRIVATE_KEY
  ),
}));

server.listen(PORT, '0.0.0.0', () => {
  console.log(`ChatBill server running on port ${PORT} (HTTP + WS)`);
  startGuardian();
});

process.on('SIGTERM', () => {
  stopGuardian();
  server.close(() => process.exit(0));
});
