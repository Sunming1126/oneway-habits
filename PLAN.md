# 接入 App Store Server API 验证订阅

## 目标
用 App Store Server API v1 查询订阅真实状态，替代当前 `server/index.js` 里本地 base64 解码 JWS 的逻辑。解决：不验签（收据可伪造）、过期判断不准（`expiresDate` 边界误判）、不处理退款/grace period。

## 凭证（已准备）
- Issuer ID: `7e9d4ec7-df95-4156-9c2c-706181fb9d53`
- Key ID: `XZH6BB39W6`
- .p8 私钥: `~/Desktop/AuthKey_XZH6BB39W6.p8`（PEM 格式，5 行）
- Bundle ID: `com.caoyuming.onesayapp`

## 改动文件

### 1. `server/package.json`
加依赖 `jsonwebtoken`（签 ES256 JWT）。部署时 `npm install` 自动装。

### 2. `server/index.js`
**新增** Apple Server API 逻辑（放在 Subscription 区块附近）：
- `makeAppleApiToken()`：用 .p8 私钥 + issuerId + keyId + bundleId 签 ES256 JWT（payload: iss/iat/exp/aud/bid，header: alg/kid/typ）
- `verifyAppleSubscription(originalTransactionId, environment)`：
  - 根据 `environment`（Sandbox/Production）选域名：sandbox → `api.storekit-sandbox.itunes.apple.com`，prod → `api.storekit.itunes.apple.com`
  - 用 Node 内置 `https` 调 `GET /inApps/v1/subscriptions/{originalTransactionId}`，带 `Authorization: Bearer <token>`
  - 解析返回的 `data[].lastTransactions[]`，按 productId 过滤出本 app 的订阅，取最新一条
  - status: 1=active、4=in_grace_period 视为有效；2=expired、3=in_billing_retry、5=revoked 视为无效
  - 返回 `{ isActive, expirySec, status }` 或 `null`（调用失败）

**改 `/api/subscription/sync` iOS 分支**（`index.js:930-1001`）：
- 保留：从 JWS 提取 `originalTransactionId/productId/environment`、productId 校验、`findAppleEntitlementOwner` 绑定检查
- **替换**：把 `appleExpirySecondsFromPayload` + `expirySec <= nowSec` 的本地判断，改成调 `verifyAppleSubscription(originalTransactionId, environment)`
  - `isActive=true` → `isPremium=true`，`subscriptionExpiry = expirySec`（API 返回的真实 expiresDate）
  - `isActive=false` → 返回 403 `APPLE_SUBSCRIPTION_EXPIRED`（用 Apple 的真实状态，不再误判）
  - API 调用失败（网络等）→ **fallback** 到当前的本地 JWS 判断（保证 Apple API 不可用时仍可用）
- 保留后续的保存逻辑（写 user 字段）

### 3. `server/deploy_onesay_ios_isolated.sh`
PM2 `env` 块加：
```
APPLE_ISSUER_ID: process.env.APPLE_ISSUER_ID || '',
APPLE_KEY_ID: process.env.APPLE_KEY_ID || '',
APPLE_BUNDLE_ID: process.env.APPLE_BUNDLE_ID || '',
APPLE_PRIVATE_KEY: process.env.APPLE_PRIVATE_KEY || '',
```

### 4. 服务器 `/var/www/onesay-ios/.env`
追加：
```
APPLE_ISSUER_ID=7e9d4ec7-df95-4156-9c2c-706181fb9d53
APPLE_KEY_ID=XZH6BB39W6
APPLE_BUNDLE_ID=com.caoyuming.onesayapp
APPLE_PRIVATE_KEY="-----BEGIN PRIVATE KEY-----
<.p8 文件内容>
-----END PRIVATE KEY-----"
```
（多行 PEM 用双引号包裹，`source` 能正确读）

## 部署步骤
1. 本地改 `package.json` + `index.js` + `deploy_onesay_ios_isolated.sh`
2. 把 .p8 内容追加到服务器 `.env`（我给命令，用 heredoc 避免转义问题）
3. 跑部署：`bash server/deploy_onesay_ios_isolated.sh`
4. **关键**：部署后按之前的坑，`source .env` + `pm2 delete` + `pm2 start`（避免 cwd 和环境变量丢失）
5. 验证 `pm2 env <id> | grep APPLE` 确认 4 个变量都有值
6. 测试：sandbox 购买月卡，看后端日志 `[QuotaService] applySubscription: response status=200, isPremium:true` + 新增的 Apple API 调用日志

## 注意事项
- Apple API 频率限制：每次购买/恢复调一次，量不大，OK
- sandbox/prod 域名分离：靠 JWS payload 的 `environment` 字段判断
- .p8 私钥敏感：不进 git，只配服务器 `.env`；`.env` 不在 release 目录（共享软链外）
- API 失败 fallback：保证 Apple API 偶发不可用时订阅仍能用本地逻辑兜底
- 现有绑定检查（`BOUND_TO_OTHER_ACCOUNT`）保留，"同一 Apple ID 给不同账号买"的问题另行处理

## 风险
- fallback 仍用本地不验签的判断，API 不可用时安全性回退（可接受，优于现状）
- Apple API 偶发 5xx 时走 fallback，可能短暂用本地判断（可接受）
