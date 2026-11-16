#!/usr/bin/env bash
# Install Docker Engine, Buildx and Compose v2 on Ubuntu 24.04 from Docker's apt repository.
# Compare with the current official page before using on a real machine: https://docs.docker.com/engine/install/ubuntu/
set -euo pipefail
if [ "$(id -u)" -ne 0 ]; then SUDO=sudo; else SUDO=""; fi
for pkg in docker.io docker-doc docker-compose podman-docker containerd runc; do
  $SUDO apt-get remove -y "$pkg" >/dev/null 2>&1 || true
done
$SUDO apt-get update
$SUDO apt-get install -y ca-certificates curl
$SUDO install -m 0755 -d /etc/apt/keyrings
$SUDO curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
$SUDO chmod a+r /etc/apt/keyrings/docker.asc
CODENAME="$(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")"
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu ${CODENAME} stable" \
  | $SUDO tee /etc/apt/sources.list.d/docker.list >/dev/null
$SUDO apt-get update
$SUDO apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
$SUDO systemctl enable --now docker || $SUDO service docker start || true
docker --version || $SUDO docker --version
echo "Installed. To use docker without sudo (root-equivalent, see lesson section 5.2): sudo usermod -aG docker \$USER and log in again."
