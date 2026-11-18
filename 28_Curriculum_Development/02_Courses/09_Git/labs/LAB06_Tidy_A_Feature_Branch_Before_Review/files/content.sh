#!/usr/bin/env bash
# C09-LAB06 shared content: the file versions that setup.sh commits and check.sh compares against.
# Sourced by setup.sh and check.sh; defines functions only.

readme_base() { # README.md on main after "docs: describe the configuration file"
  cat <<'TXT'
# brewbase-ops

Operations scripts for the Brewbase coffee-shop platform.

## Scripts

| Script | Purpose |
|---|---|
| scripts/healthcheck.sh | Checks that the orders API answers |
| scripts/rotate-logs.sh | Compresses and removes old API logs |

## Configuration

All scripts read config/ops.conf. Copy it, then change the values for your server.
TXT
}

row_disk='| scripts/disk-report.sh | Reports disk usage under /srv |'
row_backup='| scripts/backup-menu.sh | Copies the menu database to the backup directory |'

readme_section() { # $1 = "copys" (typo) or "copies"
  cat <<TXT

## Menu backups

The backup script $1 the menu database to BACKUP_DIR and keeps 14 days of copies.
Run it from cron once an hour.
TXT
}

# readme_with ROWS... SECTION_WORD : the base README with extra table rows (in order) and optionally the section
readme_with() {
  local word=$1; shift
  readme_base | awk -v rows="$(printf '%s\n' "$@")" '
    { print }
    /^\| scripts\/rotate-logs.sh/ { n = split(rows, r, "\n"); for (i = 1; i <= n; i++) if (r[i] != "") print r[i] }'
  [[ $word == none ]] || readme_section "$word"
}

healthcheck() { # $1 = timeout in seconds
  cat <<TXT
#!/usr/bin/env bash
# healthcheck.sh - is the Brewbase orders API answering?
set -euo pipefail
url=\${ORDERS_URL:-http://127.0.0.1:3000/healthz}
curl -fsS --max-time $1 "\$url"
echo
TXT
}

rotate_logs() {
  cat <<'TXT'
#!/usr/bin/env bash
# rotate-logs.sh - compress API logs older than a day, delete them after 30 days
set -euo pipefail
dir=${LOG_DIR:-/var/log/brewbase}
find "$dir" -name '*.log' -mtime +1 -exec gzip -f {} +
find "$dir" -name '*.log.gz' -mtime +30 -delete
TXT
}

disk_report() {
  cat <<'TXT'
#!/usr/bin/env bash
# disk-report.sh - disk usage of the Brewbase directories
set -euo pipefail
du -sh /srv/* 2>/dev/null | sort -h
TXT
}

ops_conf() { # $1 = with_backup (yes/no)
  printf '# brewbase-ops settings\norders_url=http://127.0.0.1:3000/healthz\nlog_dir=/var/log/brewbase\n'
  [[ $1 == yes ]] && printf 'backup_dir=/var/backups/brewbase\n'
  return 0
}

# backup_menu DIRTYPO RETENTION RETTYPO DEBUG  (each 0 or 1): the script as it looks after each messy commit.
#   backup_menu 0 1 0 0 is the finished script.
backup_menu() {
  local dirword=directory retword=retention
  [[ $1 == 1 ]] && dirword=directroy
  [[ $3 == 1 ]] && retword=retension
  printf '#!/usr/bin/env bash\n'
  printf '# backup-menu.sh - copy the menu database to the backup %s\n' "$dirword"
  printf 'set -euo pipefail\n'
  printf 'src=${MENU_DB:-/srv/brewbase/menu.db}\n'
  printf 'dest=${BACKUP_DIR:-/var/backups/brewbase}\n'
  [[ $2 == 1 ]] && printf 'keep_days=${KEEP_DAYS:-14}\n'
  printf 'mkdir -p "$dest"\n'
  printf 'cp -- "$src" "$dest/menu-$(date +%%Y%%m%%d-%%H%%M%%S).db"\n'
  [[ $4 == 1 ]] && printf 'ls -l "$dest"   # DEBUG\n'
  if [[ $2 == 1 ]]; then
    printf '# %s: delete copies older than keep_days\n' "$retword"
    printf 'find "$dest" -name '"'"'menu-*.db'"'"' -mtime +"$keep_days" -delete\n'
  fi
  return 0
}
