#!/usr/bin/env bash
# C02-LAB19 reference solution for the PRACTICE SERVER: client keys, authorized_keys with correct permissions,
# a client config with aliases and ProxyJump, then the hardening drop-in, validated with sshd -t before reload.
# Needs root (it plays both the client on "your host" and the administrator of the server). Run setup.sh first.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
state=/var/lib/c02-lab19
conf=/etc/c02-lab19
client=$state/client
[[ -f $state/sim ]] || { echo "solution.sh: run setup.sh first (practice server only)"; exit 1; }

echo "== 1. Key pairs on the 'host' (Ed25519; no passphrase only because this is an unattended script)"
for u in asha tom; do
  [[ -f $client/id_$u ]] || ssh-keygen -q -t ed25519 -N '' -C "$u@c02-lab19" -f "$client/id_$u"
done
ssh-keygen -l -f "$client/id_asha.pub"

echo "== 2. Install the public keys (what ssh-copy-id does), with the permissions sshd insists on"
for u in asha tom; do
  home=$(getent passwd "$u" | cut -d: -f6)
  install -d -o "$u" -g "$u" -m 700 "$home/.ssh"
  grep -qsF "$(cut -d' ' -f2 "$client/id_$u.pub")" "$home/.ssh/authorized_keys" || cat "$client/id_$u.pub" >> "$home/.ssh/authorized_keys"
  chown "$u:$u" "$home/.ssh/authorized_keys"; chmod 600 "$home/.ssh/authorized_keys"
  command -v restorecon >/dev/null && restorecon -R "$home/.ssh" || true
done

echo "== 3. Client configuration: aliases, known_hosts, and a jump through 'ubu1'"
cat > "$client/config" <<EOF
Host lab-ubu1
    HostName 127.0.0.1
    Port 2222
    User asha
    IdentityFile $client/id_asha
    IdentitiesOnly yes
    UserKnownHostsFile $client/known_hosts
    StrictHostKeyChecking accept-new
    BatchMode yes

Host lab-rocky1
    HostName 127.0.0.1
    Port 2222
    User asha
    IdentityFile $client/id_asha
    IdentitiesOnly yes
    UserKnownHostsFile $client/known_hosts
    StrictHostKeyChecking accept-new
    BatchMode yes
    ProxyJump lab-ubu1
EOF
chmod 600 "$client/config"
ssh -F "$client/config" lab-ubu1 'echo "logged in as $(id -un) to $(hostname) with a key"'
ssh-keygen -F '[127.0.0.1]:2222' -f "$client/known_hosts" | head -n 2

echo "== 4. Harden with a drop-in, validate, then reload (keep this session open on a real server!)"
install -m 600 "$here/files/10-c02-hardening.conf" "$conf/sshd_config.d/10-c02-hardening.conf"
/usr/sbin/sshd -t -f "$conf/sshd_config" && echo "sshd -t: configuration OK"
/usr/sbin/sshd -T -f "$conf/sshd_config" -C user=asha,host=localhost,addr=127.0.0.1 \
  | grep -E '^(permitrootlogin|passwordauthentication|kbdinteractiveauthentication|allowgroups) '
systemctl kill -s HUP c02-lab19-sshd                 # sshd re-reads its configuration on SIGHUP
sleep 1

echo "== 5. Prove it"
ssh -F "$client/config" lab-ubu1 true && echo "asha with key: allowed"
ssh -F "$client/config" -o User=tom -o IdentityFile="$client/id_tom" lab-ubu1 true 2>&1 | tail -n1 || true
ssh -p 2222 -o BatchMode=yes -o PubkeyAuthentication=no -o UserKnownHostsFile="$client/known_hosts" \
    asha@127.0.0.1 true 2>&1 | tail -n1 || true
ssh -F "$client/config" lab-rocky1 'echo "reached via ProxyJump"'
echo "c02-lab19 test file" > "$client/hello.txt"
scp -q -F "$client/config" "$client/hello.txt" lab-ubu1:/tmp/c02-lab19-hello.txt && echo "scp over the alias: OK"
