import paramiko, sys, io, json, urllib.request
sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8', errors='replace')
sys.stderr = io.TextIOWrapper(sys.stderr.buffer, encoding='utf-8', errors='replace')

BASE = "http://43.173.103.77:80"
tests = []

print("=== Testing external access on port 80 ===\n")

# Health
try:
    r = urllib.request.urlopen(f"{BASE}/health", timeout=5)
    body = r.read().decode()
    print(f"[PASS] GET /health -> {body}")
    tests.append(True)
except Exception as e:
    print(f"[FAIL] GET /health -> {e}")
    tests.append(False)

# POST message
try:
    payload = json.dumps({"id": "test-1", "text": "hello", "senderId": "u_test", "senderName": "Test"}).encode()
    req = urllib.request.Request(f"{BASE}/api/groups/g1/messages", data=payload,
        headers={"Content-Type": "application/json"}, method="POST")
    r = urllib.request.urlopen(req, timeout=5)
    print(f"[PASS] POST /api/groups/g1/messages -> status={r.status}")
    tests.append(True)
except Exception as e:
    print(f"[FAIL] POST /api/groups/g1/messages -> {e}")
    tests.append(False)

# GET messages
try:
    r = urllib.request.urlopen(f"{BASE}/api/groups/g1/messages", timeout=5)
    data = json.loads(r.read())
    print(f"[PASS] GET /api/groups/g1/messages -> count={len(data)}")
    tests.append(True)
except Exception as e:
    print(f"[FAIL] GET /api/groups/g1/messages -> {e}")
    tests.append(False)

# POST task
try:
    payload = json.dumps({"id": "task-1", "title": "Test Task", "createdBy": "u_test"}).encode()
    req = urllib.request.Request(f"{BASE}/api/groups/g1/tasks", data=payload,
        headers={"Content-Type": "application/json"}, method="POST")
    r = urllib.request.urlopen(req, timeout=5)
    print(f"[PASS] POST /api/groups/g1/tasks -> status={r.status}")
    tests.append(True)
except Exception as e:
    print(f"[FAIL] POST /api/groups/g1/tasks -> {e}")
    tests.append(False)

# PUT settings
try:
    payload = json.dumps({"membersCanCreateTasks": True}).encode()
    req = urllib.request.Request(f"{BASE}/api/groups/g1/settings", data=payload,
        headers={"Content-Type": "application/json"}, method="PUT")
    r = urllib.request.urlopen(req, timeout=5)
    print(f"[PASS] PUT /api/groups/g1/settings -> status={r.status}")
    tests.append(True)
except Exception as e:
    print(f"[FAIL] PUT /api/groups/g1/settings -> {e}")
    tests.append(False)

print(f"\n=== {sum(tests)}/{len(tests)} PASSED ===")
print(f"\nServer: {BASE}")
print(f"Health: {BASE}/health")
