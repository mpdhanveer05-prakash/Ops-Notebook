#!/usr/bin/env bash
# Fault injection for C07-LAB15, run on the Ubuntu VM. Two faults: the PowerShell subsystem line and the authorised key.
set -euo pipefail
sudo cp /etc/ssh/sshd_config /etc/ssh/sshd_config.lab15.bak
sudo sed -i '/^Subsystem[[:space:]]\+powershell/d' /etc/ssh/sshd_config
cp ~/.ssh/authorized_keys ~/.ssh/authorized_keys.lab15.bak
: > ~/.ssh/authorized_keys
sudo systemctl restart ssh
echo "Linux faults injected (backups: sshd_config.lab15.bak, authorized_keys.lab15.bak)"
