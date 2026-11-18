#!/usr/bin/env bash
# Run ON each Ubuntu 24.04 VM (dev, staging, production) as root: sudo bash prepare_vm.sh <agent-user>
# Creates the service user and folders, installs the systemd unit, and lets the pipeline agent's user restart ONLY this service.
set -euo pipefail
AGENT_USER="${1:?usage: prepare_vm.sh <agent-user>}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
id inventory >/dev/null 2>&1 || useradd --system --home /opt/inventory-api --shell /usr/sbin/nologin inventory
mkdir -p /opt/inventory-api/releases
chown -R "$AGENT_USER":inventory /opt/inventory-api
chmod -R g+rX /opt/inventory-api
install -m 644 "$HERE/inventory-api.service" /etc/systemd/system/inventory-api.service
printf '%s ALL=(root) NOPASSWD: /usr/bin/systemctl restart inventory-api\n' "$AGENT_USER" > /etc/sudoers.d/inventory-api-deploy
chmod 440 /etc/sudoers.d/inventory-api-deploy
visudo -cf /etc/sudoers.d/inventory-api-deploy
apt-get update -y && apt-get install -y curl
systemctl daemon-reload
systemctl enable inventory-api
echo "VM prepared. Register the Azure Pipelines environment agent as $AGENT_USER (portal: Environments, Add resource, Virtual machines, copy the script)."
