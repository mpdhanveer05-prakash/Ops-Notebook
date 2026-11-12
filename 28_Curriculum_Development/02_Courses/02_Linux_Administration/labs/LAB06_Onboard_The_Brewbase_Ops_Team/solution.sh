#!/usr/bin/env bash
# C02-LAB06 reference solution (ubu1 or rocky1). Re-runs itself with sudo. Idempotent.
set -euo pipefail
if [[ $EUID -ne 0 ]]; then exec sudo bash "$0" "$@"; fi
STATE=/var/lib/c02-lab06
mkdir -p "$STATE"; touch "$STATE/created" "$STATE/preexisting"
created() { grep -qx "$1" "$STATE/preexisting" || echo "$1" >> "$STATE/created"; }

# 1. groups
for g in ops dev; do
  getent group "$g" >/dev/null || { groupadd "$g"; created "$g"; }
done

# 2. people: home, bash, supplementary group, temporary password, forced change
while IFS=: read -r user full group; do
  if ! id "$user" >/dev/null 2>&1; then
    useradd -m -s /bin/bash -c "$full" -G "$group" "$user"
    created "$user"
  else
    usermod -aG "$group" "$user"
  fi
  temp=$(head -c 12 /dev/urandom | base64 | tr -d '/+=')
  echo "$user:$temp" | chpasswd
  ( umask 077; echo "$user $temp" >> /root/c02-lab06-initial-passwords.txt )
  chage -d 0 "$user"                 # password must be changed at the next login
done <<'EOF'
asha:Asha Rao:ops
ravi:Ravi Menon:ops
lena:Lena Okafor:dev
tom:Tom Becker:dev
EOF

# 3. a command-limited sudo rule, validated before it is installed
rule=$(mktemp)
cat > "$rule" <<'EOF'
# BB-2230: ops may restart only the Brewbase services
%ops ALL=(root) /usr/bin/systemctl restart brewbase-web.service, /usr/bin/systemctl restart brewbase-orders.service
EOF
visudo -cf "$rule"
install -o root -g root -m 0440 "$rule" /etc/sudoers.d/brewbase-ops
rm -f "$rule"
visudo -c

# 4. service account: system UID, no login shell, system home
if ! id brewbase >/dev/null 2>&1; then
  useradd --system --shell /usr/sbin/nologin --home-dir /var/lib/brewbase --create-home \
          --comment "Brewbase services" brewbase
  created brewbase
fi

# 5. offboard tom: lock, end his processes, then remove account and home
if id tom >/dev/null 2>&1; then
  usermod -L tom
  pkill -u tom || true
  userdel -r tom || true            # may warn that tom had no mail spool
fi

id asha; id lena; id brewbase
sudo -l -U asha
sudo -l -U lena || true
