#!/usr/bin/env python3
"""ScreenRemind 群组后端部署脚本 - 新服务器 (AirMomo)"""
import sys
import io
if sys.platform == 'win32':
    sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8', errors='replace')
    sys.stderr = io.TextIOWrapper(sys.stderr.buffer, encoding='utf-8', errors='replace')

import paramiko
import tarfile
import os
import time
import json
import urllib.request

# 新服务器配置
SERVER = "43.173.103.77"
USER = "ubuntu"
PASS = "xY2002520@409xy"
REMOTE_PORT = 8002        # PM2 内部监听端口
LISTEN_PORT = 80         # 对外端口（nginx 监听 80，腾讯云安全组默认放行）
REMOTE_DIR = "/var/www/AirMomo"
LOCAL_DIR = r"e:\bigwork\screen reminder and chatbill\server"
PM2_NAME = "screenremind-server"
SERVICE_ACCOUNT_JSON = r"e:\bigwork\screen reminder and chatbill\google下载的配置文件\light-legend-467513-f5-f28ccb039e82.json"

# ── Auto-increment version ──────────────────────────────────
PUBSPEC = os.path.join(os.path.dirname(__file__), "pubspec.yaml")
def bump_version():
    with open(PUBSPEC, encoding="utf-8") as f:
        content = f.read()
    import re
    m = re.search(r'^version:\s*(\d+)\.(\d+)\.(\d+)\+(\d+)', content, re.M)
    if not m:
        print("[WARN] Could not parse version from pubspec.yaml, skipping bump")
        return
    major, minor, patch, build = int(m.group(1)), int(m.group(2)), int(m.group(3)), int(m.group(4))
    new_build = build + 1
    new_ver = f"{major}.{minor}.{patch}+{new_build}"
    content = re.sub(
        r'^version:\s*\S+', f"version: {new_ver}", content, flags=re.M
    )
    with open(PUBSPEC, "w", encoding="utf-8") as f:
        f.write(content)
    print(f"[VERSION] Bumped to {new_ver}  (was {major}.{minor}.{patch}+{build})")

def ts(): return time.strftime("%H:%M:%S")
def step(msg): print(f"[{ts()}] {msg}")

bump_version()

# ── Build AAB ────────────────────────────────────────────────
step("[0/N] Building AAB...")
FLUTTER = r"E:\Flutter\flutter\flutter\bin\flutter.bat"
import subprocess
build_result = subprocess.run(
    [FLUTTER, "build", "appbundle", "--release"],
    cwd=os.path.dirname(os.path.abspath(__file__)),
    capture_output=True,
    encoding='utf-8', errors='replace',
    creationflags=subprocess.CREATE_NO_WINDOW if sys.platform == 'win32' else 0,
    timeout=600,
    shell=True,
)
if build_result.returncode != 0:
    print("[ERROR] Flutter build failed:")
    print(build_result.stdout[-3000:])
    print(build_result.stderr[-3000:])
    sys.exit(1)
aab_files = []
aab_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "build", "app", "outputs", "bundle", "release")
if os.path.isdir(aab_dir):
    aab_files = [f for f in os.listdir(aab_dir) if f.endswith('.aab')]
print(f"[BUILD] AAB built: {aab_files}")
print(build_result.stdout[-1000:])

step("=== ScreenRemind Server Deploy -> AirMomo (43.173.103.77) ===")

# 1. Connect
step("Connecting SSH...")
try:
    ssh = paramiko.SSHClient()
    ssh.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    ssh.connect(SERVER, 22, USER, PASS, timeout=20)
    step("SSH connected")
except Exception as e:
    step(f"SSH connection failed: {e}")
    sys.exit(1)

# 2. 初始化服务器环境
step("[1/7] Initializing server environment...")
init_cmds = (
    "set -e\n"
    "echo '=== System Update ==='\n"
    "sudo apt-get update -y\n"
    "echo '=== Installing Node.js ==='\n"
    "if ! command -v node &>/dev/null; then\n"
    "    curl -fsSL https://deb.nodesource.com/setup_20.x | sudo -E bash -\n"
    "    sudo apt-get install -y nodejs\n"
    "fi\n"
    "echo '=== Installing PM2 ==='\n"
    "sudo npm install -g pm2\n"
    "echo '=== Creating directory ==='\n"
    "sudo mkdir -p " + REMOTE_DIR + "\n"
    "sudo chown ubuntu:ubuntu " + REMOTE_DIR + "\n"
    "echo 'Node version: '$(node --version)\n"
    "echo 'PM2 version: '$(pm2 --version)\n"
    "echo 'Init done'\n"
)
stdin, stdout, stderr = ssh.exec_command(init_cmds)
out = stdout.read().decode('utf-8', errors='replace')
print(out)
err = stderr.read().decode('utf-8', errors='replace')
if err.strip(): print("STDERR:", err[:500])

# 3. Pack server files
step("[2/7] Packing server files...")
buf = io.BytesIO()
with tarfile.open(fileobj=buf, mode='w:gz') as tar:
    for root, dirs, files in os.walk(LOCAL_DIR):
        dirs[:] = [d for d in dirs if d not in ('node_modules', 'data')]
        for f in files:
            if f in ('deploy.sh',): continue
        for f in files:
            full = os.path.join(root, f)
            arc = os.path.relpath(full, LOCAL_DIR)
            tar.add(full, arc)
size_kb = len(buf.getvalue()) / 1024
step(f"    Packed: {size_kb:.0f}KB")

# 3b. Upload AAB to server
if aab_files:
    step("[3/7] Uploading AAB...")
    aab_path = os.path.join(aab_dir, aab_files[0])
    sftp = ssh.open_sftp()
    sftp.put(aab_path, "/tmp/AirMomo-latest.aab")
    aab_size_kb = os.path.getsize(aab_path) / 1024
    sftp.close()
    step(f"    AAB uploaded: {aab_files[0]} ({aab_size_kb:.0f}KB)")

# 4. Upload tarball
step("[4/7] Uploading tarball...")
sftp = ssh.open_sftp()
sftp.putfo(io.BytesIO(buf.getvalue()), "/tmp/AirMomo-deploy.tar.gz")
sftp.close()
step("    Upload done")

# 4b. Upload service account JSON
if os.path.exists(SERVICE_ACCOUNT_JSON):
    step("[4b/7] Uploading service account JSON...")
    sftp = ssh.open_sftp()
    sftp.put(SERVICE_ACCOUNT_JSON, "/tmp/AirMomo-service-account.json")
    sftp.close()
    step("    Service account JSON uploaded")
else:
    step("[4b/7] Service account JSON not found, skipping...")

# 5. Write and upload deploy shell script
step("[5/7] Writing deploy script...")
with open(os.path.join(LOCAL_DIR, "deploy.sh"), encoding="utf-8") as f:
    template = f.read()

script_content = (
    template
    .replace("REMOTE_DIR_PLACEHOLDER", REMOTE_DIR)
    .replace("REMOTE_PORT_PLACEHOLDER", str(REMOTE_PORT))
    .replace("LISTEN_PORT_PLACEHOLDER", str(LISTEN_PORT))
    .replace("PM2_NAME_PLACEHOLDER", PM2_NAME)
)

sftp = ssh.open_sftp()
sftp.putfo(io.BytesIO(script_content.encode("utf-8")), "/tmp/AirMomo-deploy.sh")
sftp.close()

# 6. Execute deploy script
step("[6/7] Executing deploy script...")
stdin, stdout, stderr = ssh.exec_command("chmod +x /tmp/AirMomo-deploy.sh && bash /tmp/AirMomo-deploy.sh")
out = stdout.read().decode('utf-8', errors='replace')
print(out)
err = stderr.read().decode('utf-8', errors='replace')
if err.strip(): print("STDERR:", err[:500])

# 7. Test endpoints
step("[7/7] Testing API endpoints...")

BASE = f"http://{SERVER}:{LISTEN_PORT}"
tests = []

try:
    r = urllib.request.urlopen(f"{BASE}/health", timeout=5)
    tests.append(("GET /health", True, "OK"))
except Exception as e:
    tests.append(("GET /health", False, str(e)[:80]))

try:
    payload = json.dumps({"id": "test-1", "text": "hello", "senderId": "u_test", "senderName": "Test"}).encode()
    req = urllib.request.Request(f"{BASE}/api/groups/g1/messages", data=payload,
        headers={"Content-Type": "application/json"}, method="POST")
    r = urllib.request.urlopen(req, timeout=5)
    tests.append(("POST /api/groups/g1/messages", True, f"status={r.status}"))
except Exception as e:
    tests.append(("POST /api/groups/g1/messages", False, str(e)))

try:
    r = urllib.request.urlopen(f"{BASE}/api/groups/g1/messages", timeout=5)
    data = json.loads(r.read())
    tests.append(("GET /api/groups/g1/messages", True, f"count={len(data)}"))
except Exception as e:
    tests.append(("GET /api/groups/g1/messages", False, str(e)))

try:
    payload = json.dumps({"id": "task-1", "title": "Test Task", "createdBy": "u_test"}).encode()
    req = urllib.request.Request(f"{BASE}/api/groups/g1/tasks", data=payload,
        headers={"Content-Type": "application/json"}, method="POST")
    r = urllib.request.urlopen(req, timeout=5)
    tests.append(("POST /api/groups/g1/tasks", True, f"status={r.status}"))
except Exception as e:
    tests.append(("POST /api/groups/g1/tasks", False, str(e)))

print("\n--- API Test Results ---")
all_pass = True
for name, ok, detail in tests:
    status = "PASS" if ok else "FAIL"
    if not ok: all_pass = False
    print(f"  [{status}] {name}: {detail}")

step(f"=== {'ALL PASSED' if all_pass else 'SOME FAILED'} ===")
print(f"\nServer: {BASE}")
print(f"Health: {BASE}/health")
ssh.close()
