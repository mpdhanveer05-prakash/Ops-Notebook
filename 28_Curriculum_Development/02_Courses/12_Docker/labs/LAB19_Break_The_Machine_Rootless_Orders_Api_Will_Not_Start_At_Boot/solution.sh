#!/usr/bin/env bash
# C12-LAB19 reference solution (run as root): fixes the four faults and starts the service.
set -euo pipefail

U=brewops
HERE="$(cd "$(dirname "$0")" && pwd)"
[ "$(id -u)" -eq 0 ] || { echo "solution: run as root" >&2; exit 2; }
id "$U" >/dev/null 2>&1 || { echo "solution: run setup.sh first" >&2; exit 2; }
UIDN="$(id -u "$U")"
RT="/run/user/$UIDN"

# fault 1: a 65536-ID range that does not overlap any existing range
start="$(awk -F: '{e = $2 + $3; if (e > m) m = e} END {print (m < 100000) ? 100000 : m}' /etc/subuid /etc/subgid)"
if ! grep -q "^$U:" /etc/subuid; then usermod --add-subuids "$start-$((start + 65535))" "$U"; fi
if ! grep -q "^$U:" /etc/subgid; then usermod --add-subgids "$start-$((start + 65535))" "$U"; fi

# faults 2 and 3: high host port and the :Z label, in the unit
install -o "$U" -g "$U" -m 644 "$HERE/files/orders-api.container.fixed" "/home/$U/.config/containers/systemd/orders-api.container"

# fault 4: lingering (this also starts the user manager now)
loginctl enable-linger "$U"
for _ in $(seq 1 30); do [ -S "$RT/bus" ] && break; sleep 1; done

# make Podman re-read the ID mapping (harmless on a fresh account), then (re)generate and start the unit
runuser -l "$U" -c "XDG_RUNTIME_DIR=$RT podman system migrate" >/dev/null 2>&1 || true
systemctl --machine="$U@.host" --user daemon-reload
systemctl --machine="$U@.host" --user restart orders-api.service

for _ in $(seq 1 90); do
  code="$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/healthz || true)"
  [ "$code" = "200" ] && break
  sleep 2
done

cat > "/home/$U/RUNBOOK.md" <<'MD'
# Rootless orders-api: runbook

1. Symptom: the pull fails with a message about insufficient UIDs or GIDs in the user namespace. Command: grep brewops /etc/subuid /etc/subgid returned nothing. Fix: usermod --add-subuids and --add-subgids with a 65536 range that overlaps no other user, then podman system migrate as the user.
2. Symptom: rootlessport cannot expose privileged port 80. Command: sysctl net.ipv4.ip_unprivileged_port_start printed 1024. Fix: PublishPort=8080:80 in the unit; the port inside the container stays 80.
3. Symptom: the container runs but /healthz is forbidden (nginx cannot read the bind mount). Command: getenforce says Enforcing and ausearch -m avc shows a denial on the directory label. Fix: add :Z to the Volume line, which relabels the directory privately for this container.
4. Symptom: the service works after a manual start but is gone after a reboot. Command: loginctl show-user brewops -p Linger said no. Fix: sudo loginctl enable-linger brewops, which starts the user manager at boot.

Reboot proof: after sudo reboot, with nobody logged in as brewops, curl http://127.0.0.1:8080/healthz returned 200 (record the who -b line and the curl result here when you do it).

Host build checklist for the next rootless service:
- the account has a home, a shell, and subuid and subgid ranges of 65536 or more;
- the unit uses a fully qualified image, a high host port and a labelled, dedicated bind-mount directory;
- Restart=always and WantedBy=default.target are set;
- lingering is enabled for the account;
- reboot the host once and test from outside before calling it done.
MD
chown "$U:$U" "/home/$U/RUNBOOK.md"
echo "solution: applied (healthz HTTP code: ${code:-unknown})"
