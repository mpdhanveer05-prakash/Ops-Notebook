#!/usr/bin/env bash
# C02-LAB08 reference solution: for each complaint, print the decisive evidence, then apply the narrowest fix.
# Run setup.sh first. Needs root: re-runs itself with sudo.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
state=/var/lib/c02-lab08

echo "== 1 menu: find the directory without x"
runuser -u asha -- namei -l /srv/brewbase-menu/today/menu.csv || true
echo "fix: others may traverse /srv/brewbase-menu (not list it)"
chmod o+x /srv/brewbase-menu
runuser -u asha -- head -n 1 /srv/brewbase-menu/today/menu.csv

echo "== 2 ravi: compare /etc/group with the running job's groups"
getent group reports
pid=$(systemctl show -p MainPID --value c02-lab08-ravi-report.service)
grep Groups "/proc/$pid/status"
echo "fix: restart the job so it starts with the new group list (the lab's version of 'log out and in')"
systemctl restart c02-lab08-ravi-report.service
sleep 2
pid=$(systemctl show -p MainPID --value c02-lab08-ravi-report.service)
grep Groups "/proc/$pid/status"

echo "== 3 brewbase-reporter: identity vs log directory owner"
systemctl show -p User --value brewbase-reporter.service
journalctl -u brewbase-reporter.service -n 3 --no-pager || true
ls -ld /var/log/brewbase-reporter
echo "fix: give the service account its own log directory"
chown brewbase:brewbase /var/log/brewbase-reporter
chmod 0750 /var/log/brewbase-reporter
systemctl reset-failed brewbase-reporter.service 2>/dev/null || true
systemctl restart brewbase-reporter.service
sleep 2

echo "== 5 deploy: attributes"
lsattr /etc/brewbase-lab08/orders.env
echo "fix: remove the immutable attribute (after asking who set it), then rerun the deploy"
chattr -i /etc/brewbase-lab08/orders.env
/usr/local/sbin/c02-lab08-deploy

if [[ -f $state/fault4 ]]; then
  echo "== 4 web page (rocky1): labels and AVCs"
  ls -Z /usr/share/nginx/html/brewbase/index.html
  ausearch -m AVC -ts recent 2>/dev/null | tail -n 2 || true
  echo "fix: restore the default label for that path"
  restorecon -Rv /usr/share/nginx/html/brewbase
fi
