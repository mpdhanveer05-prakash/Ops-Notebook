#!/usr/bin/env bash
# C02-LAB20 Part A setup (rehearsal on ubu1): build a practice SSH server "rocky1-lab" on this machine, prove that
# key login works, then break it with four faults. Ubuntu 24.04. Run as your normal user: bash setup.sh (uses sudo).
# Safe on a CI runner or your VM: the system sshd on port 22, the system firewall and your own account are untouched.
# Running it again resets everything and breaks it again.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lab20_common.sh
source "$here/files/lab20_common.sh"
require_ubuntu

echo "== 1/6 packages (openssh-server for the sshd binary, nftables for the nft command)"
need=()
[[ -x /usr/sbin/sshd ]] || need+=(openssh-server)
command -v nft >/dev/null || need+=(nftables)
if ((${#need[@]})); then
  as_root apt-get update -qq
  as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "${need[@]}"
fi

echo "== 2/6 fresh start"
lab_reset

echo "== 3/6 account $LAB_USER and client key in $CLIENT_DIR"
as_root useradd --create-home --shell /bin/bash --user-group "$LAB_USER"
as_root chmod 750 "/home/$LAB_USER"
mkdir -p "$CLIENT_DIR"; chmod 700 "$CLIENT_DIR"
ssh-keygen -q -t ed25519 -N '' -C "lab20-client" -f "$CLIENT_DIR/id_ed25519"
as_root install -d -m 700 -o "$LAB_USER" -g "$LAB_USER" "/home/$LAB_USER/.ssh"
as_root install -m 600 -o "$LAB_USER" -g "$LAB_USER" "$CLIENT_DIR/id_ed25519.pub" "/home/$LAB_USER/.ssh/authorized_keys"

echo "== 4/6 practice server configuration in $LAB_ETC"
as_root install -d -m 755 "$LAB_ETC" "$LAB_ETC/sshd_config.d"
as_root ssh-keygen -q -t ed25519 -N '' -C "rocky1-lab host key" -f "$LAB_ETC/ssh_host_ed25519_key"
as_root tee "$LAB_ETC/sshd_config" >/dev/null <<CONF
# C02-LAB20 practice server "$LAB_NAME". Not the system SSH server.
# Drop-ins come first: for most options sshd uses the FIRST value it reads.
Include $LAB_ETC/sshd_config.d/*.conf
ListenAddress $LAB_ADDR:$LAB_PORT
HostKey $LAB_ETC/ssh_host_ed25519_key
PidFile /run/lab20-sshd.pid
AuthorizedKeysFile .ssh/authorized_keys
StrictModes yes
UsePAM yes
LogLevel VERBOSE
CONF
as_root tee "$DROPIN" >/dev/null <<CONF
# Hardening for rocky1-lab (the same settings as C02-LAB19)
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
AllowGroups $LAB_USER
CONF
as_root tee "$LAB_UNIT_FILE" >/dev/null <<UNIT
[Unit]
Description=C02-LAB20 practice SSH server $LAB_NAME ($LAB_ADDR:$LAB_PORT)
After=network.target

[Service]
ExecStartPre=/bin/mkdir -p -m 0755 /run/sshd
ExecStartPre=/usr/sbin/sshd -t -f $LAB_ETC/sshd_config
ExecStart=/usr/sbin/sshd -D -f $LAB_ETC/sshd_config
ExecReload=/usr/sbin/sshd -t -f $LAB_ETC/sshd_config
ExecReload=/bin/kill -HUP \$MAINPID
KillMode=process

[Install]
WantedBy=multi-user.target
UNIT
as_root systemctl daemon-reload
as_root systemctl enable --now "$LAB_UNIT" >/dev/null
echo "$LAB_ADDR $LAB_NAME # C02-LAB20" | as_root tee -a /etc/hosts >/dev/null

{ printf '[%s]:%s ' "$LAB_NAME" "$LAB_PORT"; as_root cut -d' ' -f1,2 "$LAB_ETC/ssh_host_ed25519_key.pub"; } >"$CLIENT_DIR/known_hosts"
cat >"$CLIENT_DIR/ssh_config" <<CONF
# Client settings for the practice server. Use: ssh -F ~/lab20/ssh_config $LAB_NAME
Host $LAB_NAME
    HostName $LAB_NAME
    Port $LAB_PORT
    User $LAB_USER
    IdentityFile $CLIENT_DIR/id_ed25519
    IdentitiesOnly yes
    UserKnownHostsFile $CLIENT_DIR/known_hosts
    StrictHostKeyChecking yes
    ConnectTimeout 5
CONF

echo "== 5/6 before the break: key login works"
for _ in $(seq 25); do port_open "$LAB_ADDR" && break; sleep 0.2; done
ssh -F "$CLIENT_DIR/ssh_config" -o BatchMode=yes "$LAB_NAME" 'echo "logged in to rocky1-lab as $(id -un)"'

echo "== 6/6 breaking it"
as_root sed -i "s/^$LAB_ADDR\([[:space:]]\+$LAB_NAME\)/$LAB_WRONG_ADDR\1/" /etc/hosts
as_root nft add table "$LAB_FAMILY" "$LAB_TABLE"
as_root nft add chain "$LAB_FAMILY" "$LAB_TABLE" input '{ type filter hook input priority -10; policy accept; }'
as_root nft add rule "$LAB_FAMILY" "$LAB_TABLE" input ip daddr "$LAB_ADDR" tcp dport "$LAB_PORT" drop
as_root sed -i 's/^PasswordAuthentication no/PasswordAuthentcation no/' "$DROPIN"
as_root systemctl restart "$LAB_UNIT" >/dev/null 2>&1 || true
as_root chmod 775 "/home/$LAB_USER"

cat <<'TICKET'

=== Ticket OPS-3317 ============================================================
"Nobody can SSH to rocky1-lab since last night's hardening change. We need key
 login back for the lab20ops account - keys only, no shortcuts."
  Try it:  ssh -F ~/lab20/ssh_config rocky1-lab
=================================================================================
Diagnose layer by layer (C02-L20 section 4), one change at a time, and keep notes.
When ssh works again, run: bash check.sh
TICKET
