#!/usr/bin/env bash
# Run ON each target VM (Ubuntu 24.04) as a sudo-capable user:
#   sudo bash prepare_vm.sh "<ssh-public-key>" "<nexus-host:port>"
# Creates the 'deploy' user, installs Docker Engine + Compose v2 from Ubuntu's packages, allows the lab's HTTP registry.
set -euo pipefail
PUBKEY="${1:?usage: prepare_vm.sh '<ssh-public-key>' '<registry host:port>'}"
REGISTRY="${2:?usage: prepare_vm.sh '<ssh-public-key>' '<registry host:port>'}"
apt-get update -y
apt-get install -y docker.io docker-compose-v2 curl
id deploy >/dev/null 2>&1 || useradd --create-home --shell /bin/bash deploy
usermod -aG docker deploy
install -d -m 700 -o deploy -g deploy /home/deploy/.ssh
grep -qF "$PUBKEY" /home/deploy/.ssh/authorized_keys 2>/dev/null || echo "$PUBKEY" >> /home/deploy/.ssh/authorized_keys
chown deploy:deploy /home/deploy/.ssh/authorized_keys
chmod 600 /home/deploy/.ssh/authorized_keys
install -d -o deploy -g deploy /opt/orders-api
# The lab registry speaks plain HTTP. Never do this for a registry reachable by others.
mkdir -p /etc/docker
printf '{ "insecure-registries": ["%s"] }\n' "$REGISTRY" > /etc/docker/daemon.json
systemctl restart docker
echo "VM ready: deploy user, Docker, Compose, registry $REGISTRY allowed. Log in to the registry as deploy with a pull-only account:"
echo "  sudo -u deploy docker login $REGISTRY"
