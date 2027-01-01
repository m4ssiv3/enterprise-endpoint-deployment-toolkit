import csv
import os
import sys
import requests
import urllib3

# Suppress self-signed cert warnings for homelab Wazuh Manager
urllib3.disable_warnings(urllib3.exceptions.InsecureRequestWarning)

MANAGER_IP   = os.environ.get("WAZUH_IP")
API_USER     = os.environ.get("WAZUH_USER")
API_PASS     = os.environ.get("WAZUH_PASS")
EXPECTED_VER = "Wazuh v4.14.12"

if not all([MANAGER_IP, API_USER, API_PASS]):
    print("FAIL: Set WAZUH_IP, WAZUH_USER, and WAZUH_PASS environment variables first.")
    sys.exit(1)

BASE_URL = f"https://{MANAGER_IP}:55000"

# 1. Authenticate with Basic Auth to receive a JWT Bearer token (like Falcon OAuth2)
auth_resp = requests.post(
    f"{BASE_URL}/security/user/authenticate?raw=true",
    auth=(API_USER, API_PASS),
    verify=False,
    timeout=10,
)
auth_resp.raise_for_status()
token = auth_resp.text.strip()

# 2. Query all enrolled agents using the token
headers = {"Authorization": f"Bearer {token}"}
agents_resp = requests.get(
    f"{BASE_URL}/agents",
    headers=headers,
    verify=False,
    timeout=10,
)
agents_resp.raise_for_status()
payload = agents_resp.json()

# Wazuh returns: {"data": {"affected_items": [ {...}, {...} ]}}
agents = payload.get("data", {}).get("affected_items", [])

# 3. Inspect agent health & version drift
rows = []
unhealthy = []

for agent in agents:
    if agent.get("id") == "000":  # Skip the manager itself
        continue

    name    = agent.get("name", "unknown")
    ip      = agent.get("ip", "unknown")
    os_name = agent.get("os", {}).get("name", "unknown")
    version = agent.get("version", "unknown")
    status  = agent.get("status", "unknown")

    if status != "active" or version != EXPECTED_VER:
        unhealthy.append(f"{name} (status={status}, version={version})")

    rows.append({
        "id": agent.get("id"),
        "name": name,
        "ip": ip,
        "os": os_name,
        "version": version,
        "status": status,
    })

# 4. Print summary & export CSV
print(f"Total enrolled endpoints: {len(rows)}")
for r in rows:
    print(f"  [{r['id']}] {r['name']:15} | {r['ip']:14} | {r['os']:22} | {r['version']} | {r['status']}")

with open("fleet_health_report.csv", "w", newline="") as f:
    writer = csv.DictWriter(f, fieldnames=["id", "name", "ip", "os", "version", "status"])
    writer.writeheader()
    writer.writerows(rows)

if unhealthy:
    print("\nALERT — Unhealthy or drifted hosts detected:")
    for item in unhealthy:
        print(f"  - {item}")
    sys.exit(1)
else:
    print("\nPASS: All enrolled endpoints are active and on expected version.")
    sys.exit(0)