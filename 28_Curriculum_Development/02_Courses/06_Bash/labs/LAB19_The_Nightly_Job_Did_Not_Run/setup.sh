#!/usr/bin/env bash
# C06-LAB19 setup (broken start): install five scheduled report jobs for the bbreport account, each with a
# planted fault, and delete any reports. The lab's test clock runs every "nightly" job every minute.
#   sudo bash setup.sh
# Do not read this file before you have finished the lab: it names the faults.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
state=/var/lib/c06-lab19
mkdir -p "$state"

need=()
command -v cron >/dev/null 2>&1 || command -v crond >/dev/null 2>&1 || need+=(cron)
command -v logger >/dev/null 2>&1 || need+=(bsdutils)
if ((${#need[@]})); then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq
  apt-get install -y -qq "${need[@]}" >/dev/null
fi
cron_unit=cron
[[ -e /usr/lib/systemd/system/crond.service ]] && cron_unit=crond
systemctl enable --now "$cron_unit" >/dev/null 2>&1 || true

# The job account: an ordinary user with a home directory, not logged in.
if ! id bbreport >/dev/null 2>&1; then
  useradd --create-home --shell /bin/bash bbreport
fi
uid=$(id -u bbreport)

# Scripts and the helper command.
install -d -m 755 /opt/bb-lab19/bin /opt/bb-lab19/etc
install -m 755 "$here"/files/bin/* /opt/bb-lab19/bin/
install -m 644 "$here"/files/etc/stock.conf /opt/bb-lab19/etc/
install -m 755 "$here"/files/bbcount /usr/local/bin/bbcount
install -d -o bbreport -g bbreport -m 755 /var/lib/bb-reports
rm -f /var/lib/bb-reports/*

# Jobs 1-3: cron (faults: PATH-dependent command, unescaped %, relative config path).
install -m 644 -o root -g root "$here/files/bb-lab19.cron" /etc/cron.d/bb-lab19

# Job 4: a timer pair where the service was enabled instead of the timer.
install -m 644 "$here"/files/units/bb-menu.{service,timer} /etc/systemd/system/
systemctl daemon-reload
systemctl disable --now bb-menu.timer >/dev/null 2>&1 || true
systemctl enable bb-menu.service >/dev/null 2>&1

# Job 5: bbreport's user timer, enabled, but without linger.
loginctl disable-linger bbreport 2>/dev/null || true
loginctl terminate-user bbreport 2>/dev/null || true
ud=/home/bbreport/.config/systemd/user
install -d -o bbreport -g bbreport "$ud" "$ud/timers.target.wants"
install -m 644 -o bbreport -g bbreport "$here"/files/units/bb-stats.{service,timer} "$ud/"
ln -sfn ../bb-stats.timer "$ud/timers.target.wants/bb-stats.timer"
chown -h bbreport:bbreport "$ud/timers.target.wants/bb-stats.timer"

touch "$state/setup-done"
echo "setup: ready (broken start)."
echo "  Finance: \"None of last night's reports exist in /var/lib/bb-reports.\""
echo "  Expected reports: orders.txt, sales-YYYY-MM-DD.txt, stock.txt, menu.txt, stats.txt"
echo "  Jobs run as bbreport (uid $uid). The lab's test clock runs the nightly window every minute."
