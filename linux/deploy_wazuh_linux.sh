#!/usr/bin/env bash
set -euo pipefail

# usage: sudo ./deploy_wazuh_linux.sh <MANAGER_IP> [AGENT_VERSION] [AGENT_GROUP]

MANAGER_IP="${1:-}"
AGENT_VERSION="${2:-4.14.12}"
AGENT_GROUP="${3:-default}"

# Verify running as root

if [[ $EUID -ne 0 ]]; then
    echo "FAIL: Run this script with sudo or as root." >&2
    exit 1
fi

# Verfiy manager ip argument nwas provided

if [[ -z "$MANAGER_IP" ]]; then
    echo "Usage: sudo $0 <MANAGER_IP> [AGENT_VERSION] [AGENT_GROUP]" >&2
    exit 1
fi

# Idempotency check: skip if wazuh-agent is already active
if systemctl is-active --quiet wazuh-agent; then
    echo "SKIP: wazuh-agent is already installed and active on $(hostname)."
    exit 0
fi

# pre-flight check: verify TCP 1514 & 1515 reachability to manager
for port in 1514 1515; do
    if ! timeout 3 bash -c "</dev/tcp/$MANAGER_IP/$port" 2>/dev/null; then
    echo "FAIL: Cannot reach $MANAGER_IP on TCP port $port." >&2
    exit 1
    fi
done
echo "PASS: Manager $MANAGER_IP reachable on ports 1514 and 1515."

# download matching wazuh agent rpm

RPM_URL="https://packages.wazuh.com/4.x/yum/wazuh-agent-${AGENT_VERSION}-1.x86_64.rpm"
RPM_PATH="/tmp/wazuh-agent-${AGENT_VERSION}-1.x86_64.rpm"

echo "Downloading Wazuh Agent ${AGENT_VERSION}..."
curl -fsSL -o "$RPM_PATH" "$RPM_URL"

# install silently with manager IP & group env vars

echo "Installing Wazuh Agent pointing to ${MANAGER_IP}..."
WAZUH_MANAGER="$MANAGER_IP" WAZUH_AGENT_GROUP="$AGENT_GROUP" dnf install -y "$RPM_PATH"

# enable, start, and verify service

systemctl daemon-reload
systemctl enable --now wazuh-agent
sleep 3

if systemctl is-active --quiet wazuh-agent; then
    echo "PASS: Wazuh Agent ${AGENT_VERSION} installed and active on $(hostname)."
    rm -f "$RPM_PATH"
    exit 0
else
    echo "FAIL: wazuh-agent failed to start. Check journalctl -u wazuh-agent -n 30" >&2
    exit 1
fi