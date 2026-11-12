#!/usr/bin/env bash
# C02-LAB25 setup: turn a fresh Rocky Linux 9 VM into "legacy1", a neglected server nobody documented.
#   bash setup.sh --i-have-a-snapshot     (as your admin user on the VM; uses sudo; README says which VM)
# Faults: a failed unit nobody noticed; an unknown listening service; the hostname changed to legacy1; a pending
# kernel update that needs a reboot; the clock set five hours behind with time synchronisation disabled.
# In CI (CI=true) only the first two are applied, because the others would break or reboot the runner.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lab25_common.sh
source "$here/files/lab25_common.sh"
if [[ $IN_CI != true && ${1:-} != --i-have-a-snapshot ]]; then
  echo "ERROR: take a snapshot of the VM first, then run: bash setup.sh --i-have-a-snapshot" >&2
  exit 1
fi

echo "== 1 an old reporting job that broke when someone moved its script"
as_root install -d -m 755 "$LEGACY_DIR/bin" "$LEGACY_DIR/conf"
as_root tee "$LEGACY_DIR/bin/nightly-report.sh" >/dev/null <<'SCRIPT'
#!/usr/bin/env bash
# nightly-report.sh - writes a small disk and uptime report (legacy job, owner unknown)
{ date -u; uptime; df -h /; } > /var/tmp/nightly-report.txt
SCRIPT
as_root chmod 755 "$LEGACY_DIR/bin/nightly-report.sh"
echo "db_password=changeme" | as_root tee "$LEGACY_DIR/conf/app.ini" >/dev/null
as_root tee "/etc/systemd/system/$FAILED_UNIT.service" >/dev/null <<UNIT
[Unit]
Description=Nightly report

[Service]
Type=oneshot
ExecStart=/usr/local/bin/nightly-report.sh

[Install]
WantedBy=multi-user.target
UNIT

echo "== 2 a 'temporary' debug service someone left running"
as_root tee "/etc/systemd/system/$DEBUG_UNIT.service" >/dev/null <<UNIT
[Unit]
Description=legacy helper

[Service]
ExecStart=/usr/bin/python3 -m http.server $DEBUG_PORT --directory $LEGACY_DIR

[Install]
WantedBy=multi-user.target
UNIT
as_root systemctl daemon-reload
as_root systemctl enable "$FAILED_UNIT" "$DEBUG_UNIT" >/dev/null 2>&1
as_root systemctl start "$FAILED_UNIT" >/dev/null 2>&1 || true
as_root systemctl start "$DEBUG_UNIT"

if [[ $IN_CI == true ]]; then
  echo "== CI: hostname, kernel and clock faults skipped"
else
  echo "== 3 a new name nobody wrote down"
  as_root hostnamectl set-hostname legacy1

  echo "== 4 a kernel update installed but never booted"
  if [[ $FAMILY == rhel ]]; then
    as_root dnf -q -y upgrade 'kernel*' || true
    if ! reboot_pending; then as_root dnf -q -y reinstall "kernel-core-$(uname -r)"; fi
  else
    as_root apt-get -qq update
    as_root env DEBIAN_FRONTEND=noninteractive apt-get -qq -y install --reinstall "linux-image-$(uname -r)"
  fi

  echo "== 5 the clock: synchronisation off, five hours behind"
  as_root timedatectl set-ntp false
  as_root systemctl disable --now "$(time_unit)" >/dev/null 2>&1 || true
  as_root date -s "5 hours ago" >/dev/null
fi

cat <<'EOF'

=== Handover note (all you get) ==================================================
"This is legacy1. It runs some Brewbase reporting. The previous admin left last
 month. No docs. Someone mentioned that package updates 'sometimes fail' and that
 log times 'look odd'. It's yours now. Please make it healthy and write a runbook."
==================================================================================
Inventory first (C02-L25 section 4.5), then fix, then write the runbook at ~/runbook-legacy1.md.
When done (and after any reboot you schedule): bash check.sh
EOF
