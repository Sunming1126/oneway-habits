# ChatBill Google 登录与订阅接入指南

> 本文档提取自 ChatBill 项目（包名 `com.chatbill.app`），涵盖完整的 Android 客户端和 Python FastAPI 后端实现。
> 另一位 AI 可以按照本文档在任意新项目中快速复现这两个服务。

---

## 目录

1. [整体架构](#1-整体架构)
2. [Google Cloud Console 配置](#2-google-cloud-console-配置)
3. [Firebase 配置](#3-firebase-配置)
4. [Google Play Console 配置](#4-google-play-console-配置)
5. [后端实现（Python FastAPI）](#5-后端实现python-fastapi)
6. [Android 客户端实现（Kotlin + Jetpack Compose）](#6-android-客户端实现kotlin--jetpack-compose)
7. [部署步骤](#7-部署步骤)
8. [安全注意事项](#8-安全注意事项)

---

## 1. 整体架构

```
┌─────────────────────────────────────────────────────────────────┐
│                         Android App                               │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────────────┐ │
│  │ AuthService  │  │Subscription  │  │    Google Sign-In    │ │
│  │              │  │  Manager     │  │  (Firebase Auth SDK)  │ │
│  │ - Google登录 │  │              │  │                      │ │
│  │ - 设备匿名登录│  │ - 订阅状态   │  │                      │ │
│  │ - Token管理  │  │ - 购买流程   │  │                      │ │
│  └──────┬───────┘  └──────┬───────┘  └──────────────────────┘ │
│         │                 │                                      │
│         │  HTTP/REST      │  HTTP/PATCH                          │
└─────────┼─────────────────┼──────────────────────────────────────┘
          │                 │
          ▼                 ▼
┌─────────────────────────────────────────────────────────────────┐
│                    后端 FastAPI (Python)                         │
│  ┌────────────┐  ┌────────────┐  ┌──────────────────────────┐   │
│  │ /auth/token│  │/auth/device│  │/api/subscription/refresh│   │
│  │ Firebase   │  │ 设备匿名    │  │  Google Play API 验证   │   │
│  │ Token验证  │  │ 登录        │  │  purchase_token         │   │
│  └─────┬──────┘  └─────┬──────┘  └───────────┬──────────────┘   │
│        │                │                     │                   │
│        ▼                ▼                     ▼                   │
│  ┌────────────────────────────────────────────────────────────┐  │
│  │              PostgreSQL (用户表、会话表)                   │  │
│  │  users: id, firebase_uid, device_id, email, name,         │  │
│  │         is_premium, subscription_type,                     │  │
│  │         subscription_expiry, purchase_token               │  │
│  │  sessions: token, user_id                                 │  │
│  └────────────────────────────────────────────────────────────┘  │
│        │                                                          │
│        │  Google Play Developer API                              │
│        ▼  (验证 purchase_token)                                  │
│  ┌──────────────────────┐                                        │
│  │   Google Play Console │                                       │
│  │   订阅产品管理         │                                       │
│  └──────────────────────┘                                        │
└─────────────────────────────────────────────────────────────────┘
```

### 认证流程

```
用户打开App
    │
    ├─ 已登录（Firebase linked = true）
    │      └─ Firebase silentSignIn() → 获取 Firebase ID Token
    │          └─ POST /auth/token {id_token} → 返回 JWT session token
    │
    └─ 未登录
           ├─ 尝试 Google Sign-In（如果用户点击"登录"按钮）
           │     └─ Firebase Auth → 获取 Firebase ID Token
           │         └─ POST /auth/token {id_token} → 返回 JWT session token
           │
           └─ 匿名设备登录（静默）
                  └─ POST /auth/device {device_id}
                        └─ 返回 JWT session token（同设备永远相同账号）
```

### 订阅检查流程（双重防护）

```
用户发起语音请求
    │
    ├─ [客户端] SubscriptionManager.getSubscriptionStatus().canRecord
    │      └─ 读取本地 SharedPreferences 缓存
    │
    └─ [服务端] POST /api/asr
                  ├─ JWT token 验证
                  ├─ get_monthly_voice_count() 查询数据库
                  └─ if (!is_premium && count >= 5) → 403
```

---

## 2. Google Cloud Console 配置

### 2.1 创建项目

1. 访问 [Google Cloud Console](https://console.cloud.google.com/)
2. 新建项目（或使用已有项目）
3. 记录 **Project ID**（例如 `chatbill-2a4b0`）

### 2.2 启用 API

在 **API和服务 → 库** 中启用以下 API：

| API | 用途 |
|-----|------|
| **Identity Toolkit API** | Firebase Auth 后端验证 |
| **Google Play Developer API** | 订阅凭证服务端验证 |

### 2.3 创建 OAuth 2.0 客户端（Android）

1. **API和服务 → 凭据 → 创建凭据 → OAuth 客户端 ID**
2. 选择 **Android**
3. 填写：
   - 包名：`com.yourpackage.app`（你新项目的包名）
   - SHA-1 指纹：从 Android 调试/发布 keystore 获取

```bash
# 获取调试 keystore 的 SHA-1
keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android

# 获取发布 keystore 的 SHA-1
keytool -list -v -keystore your-release-keystore.jks -alias your-alias -storepass YOUR_STORE_PASS -keypass YOUR_KEY_PASS
```

4. 下载生成的 JSON（不需要，直接在 Firebase Console 配置）

### 2.4 创建服务账号（用于后端 Google Play 验证）

1. **API和服务 → 凭据 → 创建凭据 → 服务账号**
2. 填写名称，角色留空
3. 创建后，点击进入该服务账号
4. **密钥 → 添加密钥 → JSON** → 下载 JSON 文件（用于后端）
5. 稍后在 Google Play Console 中授权此服务账号

---

## 3. Firebase 配置

### 3.1 创建 Firebase 项目

1. 访问 [Firebase Console](https://console.firebase.google.com/)
2. 添加应用（Android），填入：
   - **Android 包名**：`com.yourpackage.app`
   - **SHA-1 指纹**（调试/发布 keystore）
3. 下载 `google-services.json`，放到 `app/` 目录下

### 3.2 google-services.json 关键结构

```json
{
  "project_info": {
    "project_number": "你的项目编号",
    "project_id": "your-project-id"
  },
  "client": [
    {
      "client_info": {
        "mobilesdk_app_id": "1:xxx:android:xxx",
        "android_client_info": {
          "package_name": "com.yourpackage.app"
        }
      },
      "oauth_client": [
        {
          "client_id": "xxx.apps.googleusercontent.com",
          "client_type": 1,
          "android_info": {
            "package_name": "com.yourpackage.app",
            "certificate_hash": "你的SHA1指纹（冒号分隔格式）"
          }
        }
      ],
      "api_key": [
        {
          "current_key": "AIzaSyxxx"
        }
      ]
    }
  ]
}
```

### 3.3 Firebase Authentication 设置

1. Firebase Console → **Authentication → 开始使用**
2. 选择 **Google** 提供商
3. 启用 Google Sign-In
4. 选择 Web client ID（在 Google Cloud Console 创建的 OAuth 2.0 Web 类型客户端）
5. 保存

### 3.4 Firebase Admin SDK（后端）

1. Firebase Console → **项目设置 → 服务账号**
2. 点击 **生成新私钥** → 下载 JSON 文件
3. 将文件重命名为 `firebase-credentials.json`，放到 `backend/` 目录
4. 后端通过此文件初始化 Firebase Admin SDK

---

## 4. Google Play Console 配置

### 4.1 创建订阅产品

1. **Google Play Console → 你的应用 → 货币化 → 商品 → 订阅**
2. 创建订阅产品：
   - **产品 ID**：`subscribe`（可自定义）
   - **周期**：月订阅 + 年订阅
3. 每个周期创建 **Base Plan**：
   - 月订阅 Base Plan ID：`monthly`
   - 年订阅 Base Plan ID：`yearly`
4. 设置价格、试用期等
5. 确保状态为 **Active**

### 4.2 授权服务账号

1. **Google Play Console → 账户详情 → 服务账号**
2. 点击 **转到 Google Cloud 服务账号**
3. 找到你创建的服务账号，点击右侧 **授权**
4. 选择你的应用，赋予以下角色：
   - 查看金融数据报告
   - 管理订阅和订阅内购

### 4.3 配置测试

- 在 **测试 → 封闭式测试** 中添加测试账号
- 测试设备上使用测试账号的 Google Play 用户登录
- 测试期间不会产生真实扣费

---

## 5. 后端实现（Python FastAPI）

### 5.1 项目结构

```
backend/
├── main.py              # 全部代码（单文件，~1300行）
├── .env                 # 环境变量
├── requirements.txt     # 依赖
├── firebase-credentials.json   # Firebase Admin SDK 凭据
└── migrate_security_fix.sql    # 数据库迁移
```

### 5.2 requirements.txt

```
fastapi==0.115.0
uvicorn[standard]==0.30.6
httpx==0.27.2
python-dotenv==1.0.1
pydantic==2.9.2
python-multipart==0.0.12
PyJWT==2.9.0
google-auth==2.35.0
asyncpg==0.30.0
firebase-admin==6.5.0
scipy
```

### 5.3 .env 配置

```env
# JWT
JWT_SECRET=change_this_to_a_random_secret_key_32chars

# 数据库
DB_HOST=127.0.0.1
DB_PORT=5432
DB_USER=postgres
DB_PASSWORD=your_password
DB_NAME=your_db

# Firebase
FIREBASE_CREDENTIALS_FILE=firebase-credentials.json
FIREBASE_PROJECT_ID=your-project-id

# 服务器
SERVER_BASE_URL=http://your-server-ip:8089

# Google Play（订阅验证，填 JSON 密钥文件路径，配置后生产可用）
GOOGLE_PLAY_SERVICE_ACCOUNT_FILE=
GOOGLE_PLAY_PACKAGE_NAME=com.yourpackage.app
```

### 5.4 数据库表结构

```sql
CREATE TABLE users (
    id VARCHAR(64) PRIMARY KEY,
    firebase_uid VARCHAR(128) UNIQUE,         -- Firebase UID（Google登录用户）
    device_id VARCHAR(128) UNIQUE,            -- 设备ID（匿名登录用户）
    email VARCHAR(255),
    name VARCHAR(255),
    picture TEXT,
    created_at BIGINT,
    last_login BIGINT,
    -- 订阅相关
    is_premium BOOLEAN DEFAULT FALSE,
    subscription_type VARCHAR(32),             -- 'monthly' 或 'yearly'
    subscription_expiry BIGINT DEFAULT 0,     -- Unix 时间戳（秒）
    purchase_token TEXT                        -- Google Play 购买凭证
);

CREATE TABLE sessions (
    token VARCHAR(512) PRIMARY KEY,
    user_id VARCHAR(64) NOT NULL REFERENCES users(id)
);
```

### 5.5 关键 API 端点

#### POST /auth/token —— Google 登录

```python
@app.post("/auth/token", response_model=AuthResponse)
async def login_with_firebase_id_token(body: LoginRequest):
    """
    验证 Firebase Google Sign-In 产生的 ID Token，
    发行自定义 JWT session token。
    """
    decoded = verify_firebase_id_token(body.id_token)
    # decoded 包含: {"uid": "...", "email": "...", "name": "...", "picture": "..."}
    user = await create_or_update_user(firebase_uid, email, name, picture)
    session_token = await create_session(user["id"])
    return AuthResponse(token=session_token, user=full_user)

class LoginRequest(BaseModel):
    id_token: str  # Firebase ID Token

class AuthResponse(BaseModel):
    token: str     # JWT session token
    user: dict     # 用户信息
```

#### POST /auth/device —— 匿名设备登录

```python
@app.post("/auth/device", response_model=AuthResponse)
async def device_login(body: DeviceLoginRequest):
    """
    匿名设备登录。
    device_id 基于稳定标识（Android ID），同一设备永远复用同一账号。
    """
    device_id = body.device_id.strip()
    # 稳定设备ID生成算法（Android端）：
    # Base64(MD5(Android_ID + packageName)).take(32)
    existing = await get_user_by_device_id(device_id)
    if existing:
        # 复用已有账号
        user = existing
        await update_last_login(user["id"])
    else:
        # 创建新账号
        user = await create_or_update_user(
            firebase_uid=f"device_{device_id}",
            email=f"{device_id}@device.local",
            name=f"用户{device_id[:8]}",
            picture="",
            device_id=device_id
        )
    session_token = await create_session(user["id"])
    return AuthResponse(token=session_token, user=full_user)

class DeviceLoginRequest(BaseModel):
    device_id: str  # 稳定设备标识
```

#### GET /api/user/quota —— 获取配额状态

```python
@app.get("/api/user/quota")
async def get_quota(current_user: dict = Depends(get_current_user)):
    """返回权威配额数据（后端数据库统计）"""
    monthly_count = await get_monthly_voice_count(current_user["id"])
    premium = await is_premium(current_user)
    return {
        "monthly_count": monthly_count,
        "monthly_limit": 5,
        "is_premium": premium,
        "subscription_type": current_user.get("subscription_type"),
        "subscription_expiry": current_user.get("subscription_expiry"),
        "can_record": premium or monthly_count < 5,
    }
```

#### PATCH /api/subscription/refresh —— 同步订阅状态

```python
class RefreshSubscriptionRequest(BaseModel):
    is_premium: bool = False
    subscription_type: str | None = None
    subscription_expiry: int = 0
    purchase_token: str | None = None

@app.patch("/api/subscription/refresh", response_model=RefreshSubscriptionResponse)
async def refresh_subscription(body: RefreshSubscriptionRequest, current_user: dict = Depends(get_current_user)):
    """
    App 在 Google Play 购买后调用此接口同步订阅状态。
    如果 is_premium=True，后端通过 Google Play Developer API 验证 purchase_token。
    """
    if body.is_premium and body.purchase_token:
        verified = await verify_google_play_subscription(body.purchase_token)
        if verified:
            # 以 Google Play 返回的过期时间为准
            body.subscription_expiry = int(verified["latestExpiryTimeMillis"] / 1000)
    await set_user_subscription(
        user_id=current_user["id"],
        is_premium=body.is_premium,
        subscription_type=body.subscription_type,
        subscription_expiry=body.subscription_expiry,
        purchase_token=body.purchase_token,
    )
    return RefreshSubscriptionResponse(status="ok")
```

### 5.6 JWT Token 验证

```python
async def get_current_user(request: Request) -> dict:
    """FastAPI 依赖：验证 Authorization: Bearer <token>"""
    auth_header = request.headers.get("Authorization", "")
    token = auth_header.replace("Bearer ", "")
    session = await verify_token(token)  # JWT decode + sessions 表校验
    user = await get_user_info(session["user_id"])
    return user

async def verify_token(token: str) -> dict | None:
    """双重验证：(1) JWT 签名 (2) sessions 表存在"""
    try:
        payload = jwt.decode(token, JWT_SECRET, algorithms=["HS256"])
        pool = await get_pool()
        row = await pool.fetchrow("SELECT * FROM sessions WHERE token = $1", token)
        return dict(row) if row else None
    except (jwt.ExpiredSignatureError, jwt.InvalidTokenError):
        return None
```

### 5.7 Google Play 订阅验证（生产级）

```python
async def verify_google_play_subscription(purchase_token: str) -> dict | None:
    """
    通过 Google Play Developer API 验证购买凭证。
    使用服务账号 OAuth2 JWT 换取 Access Token，
    再调用 subscriptionsv2 API 查询订阅状态。
    """
    access_token = await _get_google_play_access_token()
    if not access_token:
        return None

    url = (
        f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications"
        f"/{GOOGLE_PLAY_PACKAGE_NAME}/purchases/subscriptionsv2/tokens/{purchase_token}"
    )
    resp = await httpx.AsyncClient().get(
        url,
        headers={"Authorization": f"Bearer {access_token}"},
        params={"packageName": GOOGLE_PLAY_PACKAGE_NAME},
    )
    if resp.status_code == 200:
        return resp.json()  # 包含 latestExpiryTimeMillis 等字段
    return None
```

---

## 6. Android 客户端实现（Kotlin + Jetpack Compose）

### 6.1 Gradle 依赖

**项目级 build.gradle.kts:**
```kotlin
plugins {
    alias(libs.plugins.android.application) apply false
    alias(libs.plugins.kotlin.compose) apply false
    alias(libs.plugins.google.services) apply false
    alias(libs.plugins.ksp) apply false
}
```

**app/build.gradle.kts:**
```kotlin
plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.google.services)
    alias(libs.plugins.ksp)
}

android {
    namespace = "com.yourpackage.app"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.yourpackage.app"
        minSdk = 26
        targetSdk = 35
        versionCode = 1
        versionName = "1.0.0"
    }

    buildFeatures {
        compose = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    // Compose
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.material3)

    // Firebase
    implementation(platform(libs.firebase.bom))
    implementation(libs.firebase.auth)
    implementation(libs.play.services.auth)

    // Google Play Billing
    implementation(libs.play.services.billing)

    // 网络
    implementation(libs.okhttp)
    implementation(libs.gson)

    // 协程
    implementation(libs.kotlinx.coroutines.core)
    implementation(libs.kotlinx.coroutines.android)

    // Lifecycle
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
}
```

### 6.2 AndroidManifest.xml

```xml
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET" />
    <!-- 录音权限（如需语音功能） -->
    <uses-permission android:name="android.permission.RECORD_AUDIO" />

    <application
        android:name=".YourApplication"
        android:allowBackup="true"
        android:networkSecurityConfig="@xml/network_security_config"
        android:usesCleartextTraffic="true">
        <activity
            android:name=".MainActivity"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
```

### 6.3 Application 类初始化

```kotlin
class YourApplication : Application() {
    lateinit var authService: AuthService
        private set
    lateinit var subscriptionManager: SubscriptionManager
        private set
    lateinit var prefs: SharedPreferences
        private set

    val serverBaseUrl = "http://YOUR_SERVER_IP:8089"

    override fun onCreate() {
        super.onCreate()
        instance = this
        prefs = getSharedPreferences("your_app_prefs", Context.MODE_PRIVATE)

        // AuthService 管理登录状态和 token
        authService = AuthService(this, prefs)
        authService.setBaseUrl(serverBaseUrl)

        // SubscriptionManager 管理订阅和 Billing
        subscriptionManager = SubscriptionManager(this)
        subscriptionManager.initialize()
    }

    fun syncAuthTokenToServices() {
        val token = authService.getAuthToken()
        // 通知所有使用 token 的服务更新
    }

    companion object {
        lateinit var instance: YourApplication
            private set
    }
}
```

### 6.4 AuthService —— 认证服务

```kotlin
class AuthService(private val context: Context, private val prefs: SharedPreferences) {

    private val client = OkHttpClient.Builder()
        .connectTimeout(30, TimeUnit.SECONDS)
        .build()

    var baseUrl: String = "http://YOUR_SERVER_IP:8089"
        private set

    // Firebase Auth
    private val firebaseAuth: FirebaseAuth = FirebaseAuth.getInstance()

    private val gso = GoogleSignInOptions.Builder(GoogleSignInOptions.DEFAULT_SIGN_IN)
        .requestIdToken("YOUR_WEB_CLIENT_ID.apps.googleusercontent.com")
        .requestEmail()
        .build()

    val googleSignInClient: GoogleSignInClient = GoogleSignIn.getClient(context, gso)

    private val _authState = MutableStateFlow(loadAuthStateFromPrefs())
    val authState: StateFlow<AuthState> = _authState

    fun getAuthToken(): String? = prefs.getString("auth_token", null)

    // 稳定设备ID（不含时间戳，重装也不变）
    fun getDeviceId(): String {
        val stored = prefs.getString("device_id", null)
        if (stored != null) return stored
        val androidId = Settings.Secure.getString(
            context.contentResolver,
            Settings.Secure.ANDROID_ID
        ) ?: ""
        val deviceId = generateDeviceId(androidId)
        prefs.edit().putString("device_id", deviceId).apply()
        return deviceId
    }

    private fun generateDeviceId(androidId: String): String {
        val raw = androidId + context.packageName  // 不含时间戳！
        val bytes = raw.toByteArray(Charsets.UTF_8)
        return Base64.encodeToString(bytes, Base64.NO_WRAP).take(32)
    }

    // 确保已登录（匿名或 Google）
    suspend fun ensureLoggedIn(): Boolean = withContext(Dispatchers.IO) {
        if (isLoggedIn()) return@withContext true

        // 如果绑定了 Google，尝试静默登录
        if (isFirebaseLinked()) {
            trySilentFirebaseLogin()
        }

        // 否则匿名设备登录
        deviceLogin()
    }

    private suspend fun deviceLogin(): Boolean = withContext(Dispatchers.IO) {
        val deviceId = getDeviceId()
        val requestBody = JsonObject().apply {
            addProperty("device_id", deviceId)
        }
        val response = client.newCall(Request.Builder()
            .url("$baseUrl/auth/device")
            .post(requestBody.toString().toRequestBody("application/json"))
            .build()
        ).execute()

        if (response.isSuccessful) {
            val json = JsonParser.parseString(response.body!!.string()).asJsonObject
            val token = json.get("token")!!.asString
            prefs.edit()
                .putString("auth_token", token)
                .putBoolean("is_logged_in", true)
                .putBoolean("is_firebase_linked", false)
                .apply()
            _authState.value = AuthState(isLoggedIn = true, isFirebaseLinked = false)
            return@withContext true
        }
        false
    }

    // Google 登录
    suspend fun signInWithGoogle(idToken: String): Boolean = withContext(Dispatchers.IO) {
        val firebaseToken = signInToFirebase(idToken)  // Firebase Auth with credential
        exchangeFirebaseTokenForSession(firebaseToken)
    }

    // 用 Firebase Token 换 session token
    private suspend fun exchangeFirebaseTokenForSession(firebaseToken: String): Boolean {
        val body = JsonObject().apply { addProperty("id_token", firebaseToken) }
        val response = client.newCall(Request.Builder()
            .url("$baseUrl/auth/token")
            .post(body.toString().toRequestBody("application/json"))
            .build()
        ).execute()

        if (response.isSuccessful) {
            val json = JsonParser.parseString(response.body!!.string()).asJsonObject
            val token = json.get("token")!!.asString
            val userJson = json.getAsJsonObject("user")
            prefs.edit()
                .putString("auth_token", token)
                .putBoolean("is_logged_in", true)
                .putBoolean("is_firebase_linked", true)
                .apply()
            return true
        }
        return false
    }

    fun isLoggedIn(): Boolean = prefs.getBoolean("is_logged_in", false)
    fun isFirebaseLinked(): Boolean = prefs.getBoolean("is_firebase_linked", false)

    fun signOut() {
        prefs.edit()
            .remove("auth_token")
            .remove("is_logged_in")
            .remove("is_firebase_linked")
            .apply()
        googleSignInClient.signOut()
        _authState.value = AuthState()
    }
}
```

### 6.5 SubscriptionManager —— 订阅管理

```kotlin
class SubscriptionManager(private val context: Context) : PurchasesUpdatedListener {

    companion object {
        const val PREFS_NAME = "your_app_subscription"
        const val KEY_SUBSCRIPTION_STATUS = "subscription_status_json"
        const val PRODUCT_ID = "subscribe"          // Google Play Console 的产品 ID
        const val BASE_PLAN_MONTHLY = "monthly"
        const val BASE_PLAN_YEARLY = "yearly"
    }

    private val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    private val gson = Gson()
    private val scope = CoroutineScope(Dispatchers.IO)
    private val httpClient = OkHttpClient.Builder().connectTimeout(15, TimeUnit.SECONDS).build()

    private var billingClient: BillingClient? = null
    private var productDetails: ProductDetails? = null
    private var _isConnected = false
    val isConnected: Boolean get() = _isConnected

    // === 初始化 ===
    fun initialize() {
        billingClient = BillingClient.newBuilder(context)
            .setListener(this)
            .enablePendingPurchases()  // 必须调用
            .build()
        billingClient?.startConnection(object : BillingClientStateListener {
            override fun onBillingSetupFinished(result: BillingResult) {
                if (result.responseCode == BillingClient.BillingResponseCode.OK) {
                    _isConnected = true
                    queryProductDetails()
                    refreshPurchases()  // 启动时同步订阅状态
                }
            }
            override fun onBillingServiceDisconnected() {
                _isConnected = false
            }
        })
    }

    // === 查询产品信息 ===
    private fun queryProductDetails() {
        val productList = listOf(
            QueryProductDetailsParams.Product.newBuilder()
                .setProductType(BillingClient.ProductType.SUBS)
                .setProductId(PRODUCT_ID)
                .build()
        )
        billingClient?.queryProductDetailsAsync(
            QueryProductDetailsParams.newBuilder().setProductList(productList).build()
        ) { _, details ->
            productDetails = details.firstOrNull { it.productId == PRODUCT_ID }
        }
    }

    // === 发起订阅购买 ===
    suspend fun launchMonthlySubscription(activity: Activity): Boolean {
        return launchSubscription(activity, BASE_PLAN_MONTHLY)
    }
    suspend fun launchYearlySubscription(activity: Activity): Boolean {
        return launchSubscription(activity, BASE_PLAN_YEARLY)
    }

    private suspend fun launchSubscription(activity: Activity, basePlanId: String): Boolean {
        if (billingClient?.isReady != true || productDetails == null) return false
        val offers = productDetails!!.subscriptionOfferDetails ?: return false
        val offerToken = offers.firstOrNull { it.basePlanId == basePlanId }?.offerToken ?: return false

        val params = BillingFlowParams.newBuilder()
            .setProductDetailsParamsList(listOf(
                BillingFlowParams.ProductDetailsParams.newBuilder()
                    .setProductDetails(productDetails!!)
                    .setOfferToken(offerToken)
                    .build()
            ))
            .build()

        return billingClient?.launchBillingFlow(activity, params)?.responseCode == BillingClient.BillingResponseCode.OK
    }

    // === 购买结果回调 ===
    override fun onPurchasesUpdated(result: BillingResult, purchases: List<Purchase>?) {
        if (result.responseCode == BillingClient.BillingResponseCode.OK && !purchases.isNullOrEmpty()) {
            scope.launch {
                purchases.forEach { purchase ->
                    // 必须 Acknowledge
                    if (!purchase.isAcknowledged) {
                        billingClient?.acknowledgePurchase(
                            AcknowledgePurchaseParams.newBuilder()
                                .setPurchaseToken(purchase.purchaseToken)
                                .build()
                        ) { _ -> }
                    }
                    // 保存状态
                    saveStatus(SubscriptionStatus(
                        isPremium = true,
                        subscriptionType = if (purchase.products.firstOrNull()?.contains("year") == true) "yearly" else "monthly",
                        expiryTimestamp = purchase.expiryTimeMillis / 1000,
                        purchaseToken = purchase.purchaseToken
                    ))
                }
                syncWithBackend()  // 同步到后端
            }
        }
    }

    // === 同步订阅状态 ===
    fun refreshPurchases() {
        scope.launch {
            fetchBackendSubscription()   // 从后端获取权威数据
            queryAndProcessPurchases()   // 查询 Google Play
            syncWithBackend()            // 推送本地状态到后端
        }
    }

    // 从后端获取权威订阅数据（配额完全由后端控制）
    private suspend fun fetchBackendSubscription() {
        val token = getAuthToken() ?: return
        val response = httpClient.newCall(Request.Builder()
            .url("$BASE_URL/api/user/quota")
            .get()
            .addHeader("Authorization", "Bearer $token")
            .build()
        ).execute()

        if (response.isSuccessful) {
            val json = gson.fromJson(response.body?.string(), Map::class.java)
            val status = SubscriptionStatus(
                isPremium = json["is_premium"] as? Boolean ?: false,
                subscriptionType = json["subscription_type"] as? String,
                expiryTimestamp = (json["subscription_expiry"] as? Number)?.toLong() ?: 0L,
                monthlyUsageCount = (json["monthly_count"] as? Number)?.toInt() ?: 0
            )
            saveStatus(status)
        }
    }

    // 推送订阅状态到后端（携带 purchase_token）
    private suspend fun syncWithBackend() {
        val token = getAuthToken() ?: return
        val status = getSubscriptionStatus()
        val json = gson.toJson(mapOf(
            "is_premium" to status.isPremium,
            "subscription_type" to status.subscriptionType,
            "subscription_expiry" to status.expiryTimestamp,
            "purchase_token" to status.purchaseToken
        ))
        httpClient.newCall(Request.Builder()
            .url("$BASE_URL/api/subscription/refresh")
            .patch(json.toRequestBody("application/json"))
            .addHeader("Authorization", "Bearer $token")
            .build()
        ).execute()
    }

    // === 状态读写 ===
    fun getSubscriptionStatus(): SubscriptionStatus {
        val json = prefs.getString(KEY_SUBSCRIPTION_STATUS, null)
        return if (json != null) {
            try { gson.fromJson(json, SubscriptionStatus::class.java) }
            catch (_: Exception) { SubscriptionStatus() }
        } else { SubscriptionStatus() }
    }

    private fun saveStatus(status: SubscriptionStatus) {
        prefs.edit().putString(KEY_SUBSCRIPTION_STATUS, gson.toJson(status)).apply()
    }

    private fun getAuthToken(): String? {
        return context.getSharedPreferences("your_app_prefs", Context.MODE_PRIVATE)
            .getString("auth_token", null)
    }
}
```

### 6.6 SubscriptionStatus 数据模型

```kotlin
data class SubscriptionStatus(
    val isPremium: Boolean = false,
    val subscriptionType: String? = null,   // "monthly" 或 "yearly"
    val expiryTimestamp: Long = 0L,         // Unix 时间戳（秒）
    val monthlyUsageCount: Int = 0,        // 从后端获取
    val monthlyLimit: Int = 5,
    val purchaseToken: String? = null       // Google Play purchase token
) {
    val canRecord: Boolean
        get() = isPremium || monthlyUsageCount < monthlyLimit

    val displayExpiry: String?
        get() = if (expiryTimestamp > 0) {
            SimpleDateFormat("yyyy-MM-dd", Locale.getDefault())
                .format(Date(expiryTimestamp * 1000))
        } else null
}
```

### 6.7 MeScreen 中的 Google 登录按钮

```kotlin
@Composable
fun MeScreen(viewModel: MeViewModel) {
    val uiState by viewModel.uiState.collectAsState()
    val launcher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.StartActivityForResult()
    ) { result ->
        viewModel.handleGoogleSignInResult(result.data)
    }

    // 登录按钮
    if (!uiState.isLoggedIn) {
        Button(onClick = {
            val signInIntent = authService.googleSignInClient.signInIntent
            launcher.launch(signInIntent)
        }) {
            Text("Sign in with Google")
        }
    } else {
        // 显示用户信息
        Text("Logged in as ${uiState.userName}")
        Text("Email: ${uiState.userEmail}")
        Button(onClick = { viewModel.signOut() }) {
            Text("Sign out")
        }
    }
}
```

### 6.8 Paywall 对话框

```kotlin
@Composable
fun PaywallDialog(
    subscriptionManager: SubscriptionManager,
    currentStatus: SubscriptionStatus,
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val activity = context as? Activity
    val scope = rememberCoroutineScope()

    var isPurchasing by remember { mutableStateOf(false) }

    val monthlyPrice = subscriptionManager.getMonthlyProductDetails()
        ?.subscriptionOfferDetails
        ?.firstOrNull { it.basePlanId == SubscriptionManager.BASE_PLAN_MONTHLY }
        ?.pricingPhases?.pricingPhaseList?.lastOrNull()?.formattedPrice
        ?: "..."

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Upgrade to Premium") },
        text = {
            Column {
                Text("Free version: ${currentStatus.monthlyUsageCount}/${currentStatus.monthlyLimit} records/month")
                Spacer(Modifier.height(16.dp))
                Text("Monthly: $monthlyPrice")
            }
        },
        confirmButton = {
            Button(onClick = {
                if (activity != null) {
                    scope.launch {
                        isPurchasing = true
                        val ok = subscriptionManager.launchMonthlySubscription(activity)
                        isPurchasing = false
                        if (ok) onDismiss()
                    }
                }
            }) {
                Text(if (isPurchasing) "Loading..." else "Subscribe")
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("Later") }
        }
    )
}
```

### 6.9 ViewModel 中检查订阅

```kotlin
class YourViewModel(
    private val subscriptionManager: SubscriptionManager
) : ViewModel() {

    fun onRecordPress() {
        val status = subscriptionManager.getSubscriptionStatus()
        if (!status.canRecord) {
            // 显示 Paywall
            _uiState.update { it.copy(showPaywall = true) }
            return
        }
        // 执行录音逻辑...
    }
}
```

---

## 7. 部署步骤

### 7.1 后端部署

```bash
# 1. 安装依赖
cd backend
pip install -r requirements.txt

# 2. 创建数据库（PostgreSQL）
psql -U postgres -c "CREATE DATABASE your_db;"

# 3. 运行迁移（自动建表）
# 首次启动 main.py 会自动 CREATE TABLE IF NOT EXISTS

# 4. 启动服务
python main.py
# 或使用 uvicorn
uvicorn main:app --host 0.0.0.0 --port 8089 --reload

# 生产环境使用 systemd
sudo systemctl enable snapbill
```

### 7.2 Android 端配置

1. 将 `google-services.json` 放到 `app/` 目录
2. 修改 `AuthService` 中的 Web Client ID（`requestIdToken`）为你的 OAuth 2.0 Web Client ID
3. 修改 `SubscriptionManager.PRODUCT_ID` 为你的 Google Play 订阅产品 ID
4. 修改所有服务 URL 中的服务器 IP 为你的服务器地址
5. 修改包名（AndroidManifest, build.gradle.kts, google-services.json）

### 7.3 Google Play 内测配置

1. **Google Play Console → 测试 → 封闭式测试**
2. 添加测试账号（Google 邮箱）
3. 测试设备上的 Google Play 登录该测试账号
4. 应用上架前使用内测轨道测试订阅流程

---

## 8. 安全注意事项

### 8.1 后端必须验证 purchase_token

`/api/subscription/refresh` 绝对不能信任客户端传来的 `is_premium`，必须通过 Google Play Developer API 验证 `purchase_token`：

```python
# 错误示例（可被绕过）：
async def refresh_subscription(body):
    await set_user_subscription(user_id, is_premium=body.is_premium, ...)  # ❌ 不安全

# 正确示例：
async def refresh_subscription(body):
    if body.is_premium:
        verified = await verify_google_play_subscription(body.purchase_token)
        if not verified:
            raise HTTPException(403, "Invalid purchase token")
    await set_user_subscription(...)
```

### 8.2 设备 ID 必须稳定且唯一

设备 ID 不能包含 `System.currentTimeMillis()`，否则每次打开 App 都生成新 ID：

```kotlin
// ❌ 错误：每次调用都不同
val deviceId = Base64(androidId + packageName + System.currentTimeMillis())

// ✓ 正确：稳定标识
val deviceId = Base64(androidId + packageName)
```

### 8.3 配额统计必须在后端

配额（每月记录条数）必须由后端数据库统计，绝不能信任客户端上报的数据：

```python
# 正确：后端统计
async def get_monthly_voice_count(user_id: str) -> int:
    pool = await get_pool()
    row = await pool.fetchrow(
        "SELECT COUNT(*) FROM bills WHERE user_id = $1 AND timestamp >= $2",
        user_id, month_start  # 服务器时间
    )
    return int(row["count"])
```

### 8.4 JWT Secret 必须随机且持久

```python
# ❌ 错误：每次启动都用新密钥，旧 token 全部失效
JWT_SECRET = os.urandom(32).hex()

# ✓ 正确：从环境变量读取，固定值
JWT_SECRET = os.getenv("JWT_SECRET")
if not JWT_SECRET:
    raise Exception("JWT_SECRET must be set")
```

### 8.5 Firebase Web Client ID 不能泄露

`google-services.json` 中的 Web Client ID（client_type: 3）是公开的，不算泄露。但 OAuth Android Client ID 的 SHA-1 必须与实际 keystore 匹配。
