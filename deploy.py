#!/usr/bin/env python3
"""ScreenRemind 群组后端部署脚本"""
import sys
import io
# Fix Windows GBK encoding issue
if sys.platform == 'win32':
    sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8', errors='replace')
    sys.stderr = io.TextIOWrapper(sys.stderr.buffer, encoding='utf-8', errors='replace')

import paramiko
import tarfile
import os
import time
import json
import urllib.request

SERVER = "43.156.153.167"
USER = "root"
PASS = "Tencent@123456"
PORT = 8002
REMOTE_DIR = "/root/screenremind-server"
LOCAL_DIR = r"F:\AI-chuhai\screenremind-app\screenremind\server"
PM2_NAME = "screenremind-server"

def ts(): return time.strftime("%H:%M:%S")
def step(msg): print(f"[{ts()}] {msg}")

step("=== ScreenRemind Server Deploy (port 8022) ===")

# 1. Connect
step("Connecting SSH...")
ssh = paramiko.SSHClient()
ssh.set_missing_host_key_policy(paramiko.AutoAddPolicy())
ssh.connect(SERVER, 22, USER, PASS, timeout=15)
step("SSH connected")

# 2. Pack server files
step("[1/4] Packing server files...")
buf = io.BytesIO()
with tarfile.open(fileobj=buf, mode='w:gz') as tar:
    for root, dirs, files in os.walk(LOCAL_DIR):
        dirs[:] = [d for d in dirs if d not in ('node_modules', 'data')]
        for f in files:
            full = os.path.join(root, f)
            arc = os.path.relpath(full, LOCAL_DIR)
            tar.add(full, arc)
size_kb = len(buf.getvalue()) / 1024
step(f"    Packed: {size_kb:.0f}KB")

# 3. Upload
step("[2/4] Uploading...")
sftp = ssh.open_sftp()
sftp.putfo(io.BytesIO(buf.getvalue()), "/tmp/screenremind-server-deploy.tar.gz")
sftp.close()
step("    Upload done")

# 4. Remote deploy
step("[3/4] Remote deploy...")
cmds = f"""
set -e
echo "Backing up data directory..."
if [ -d {REMOTE_DIR}/data ]; then
  cp -r {REMOTE_DIR}/data /tmp/screenremind-data-backup
  echo "  Backed up $(ls /tmp/screenremind-data-backup | wc -l) data files"
else
  echo "  No existing data to back up"
fi

echo "Extracting new code..."
rm -rf {REMOTE_DIR}
mkdir -p {REMOTE_DIR}
tar -xzf /tmp/screenremind-server-deploy.tar.gz -C {REMOTE_DIR}
mkdir -p {REMOTE_DIR}/data

echo "Restoring data directory..."
if [ -d /tmp/screenremind-data-backup ]; then
  cp -r /tmp/screenremind-data-backup/. {REMOTE_DIR}/data/
  rm -rf /tmp/screenremind-data-backup
  echo "  Restored data files"
fi

echo "Installing deps..."
cd {REMOTE_DIR}
npm install --production

echo "Configuring firewall..."
command -v ufw &>/dev/null && ufw allow {PORT}/tcp 2>/dev/null || true

echo "Starting PM2..."
command -v pm2 &>/dev/null || npm install -g pm2
pm2 delete {PM2_NAME} 2>/dev/null || true
sleep 1
cd {REMOTE_DIR}
pm2 start index.js --name {PM2_NAME} --cwd {REMOTE_DIR}
pm2 save
sleep 2
echo "Health check:"
curl -s http://localhost:{PORT}/health
"""
stdin, stdout, stderr = ssh.exec_command(cmds)
out = stdout.read().decode('utf-8', errors='replace')
print(out)
err = stderr.read().decode('utf-8', errors='replace')
if err.strip(): print("STDERR:", err[:500])

# 5. Test endpoints
step("[4/4] Testing API endpoints...")

BASE = f"http://{SERVER}:{PORT}"
tests = []

# Health
try:
    r = urllib.request.urlopen(f"{BASE}/health", timeout=5)
    tests.append(("GET /health", True, "OK"))
except Exception as e:
    tests.append(("GET /health", False, str(e)[:80]))

# POST message
try:
    payload = json.dumps({"id": "test-1", "text": "hello", "senderId": "u_test", "senderName": "Test"}).encode()
    req = urllib.request.Request(f"{BASE}/api/groups/g1/messages", data=payload,
        headers={"Content-Type": "application/json"}, method="POST")
    r = urllib.request.urlopen(req, timeout=5)
    tests.append(("POST /api/groups/g1/messages", True, f"status={r.status}"))
except Exception as e:
    tests.append(("POST /api/groups/g1/messages", False, str(e)))

# GET messages
try:
    r = urllib.request.urlopen(f"{BASE}/api/groups/g1/messages", timeout=5)
    data = json.loads(r.read())
    tests.append(("GET /api/groups/g1/messages", True, f"count={len(data)}"))
except Exception as e:
    tests.append(("GET /api/groups/g1/messages", False, str(e)))

# POST task
try:
    payload = json.dumps({"id": "task-1", "title": "Test Task", "createdBy": "u_test"}).encode()
    req = urllib.request.Request(f"{BASE}/api/groups/g1/tasks", data=payload,
        headers={"Content-Type": "application/json"}, method="POST")
    r = urllib.request.urlopen(req, timeout=5)
    tests.append(("POST /api/groups/g1/tasks", True, f"status={r.status}"))
except Exception as e:
    tests.append(("POST /api/groups/g1/tasks", False, str(e)))

# Settings + Permissions
try:
    payload = json.dumps({"membersCanCreateTasks": True}).encode()
    req = urllib.request.Request(f"{BASE}/api/groups/g1/settings", data=payload,
        headers={"Content-Type": "application/json"}, method="PUT")
    r = urllib.request.urlopen(req, timeout=5)
    tests.append(("PUT /api/groups/g1/settings", True, f"status={r.status}"))
except Exception as e:
    tests.append(("PUT /api/groups/g1/settings", False, str(e)))

try:
    r = urllib.request.urlopen(f"{BASE}/api/groups/g1/permissions?userId=u_owner", timeout=5)
    data = json.loads(r.read())
    tests.append(("GET /api/groups/g1/permissions", True, f"canCreateTask={data.get('canCreateTask')}"))
except Exception as e:
    tests.append(("GET /api/groups/g1/permissions", False, str(e)))

# Print results
print("\n--- API Test Results ---")
all_pass = True
for name, ok, detail in tests:
    status = "PASS" if ok else "FAIL"
    if not ok: all_pass = False
    print(f"  [{status}] {name}: {detail}")

step(f"=== {'ALL PASSED' if all_pass else 'SOME FAILED, check above'} ===")
print(f"\nServer: {BASE}")
print(f"Health: {BASE}/health")
ssh.close()
