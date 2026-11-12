#!/usr/bin/env bash
# C02-LAB22 helper: print the averages that matter from one sar recording, as "name=value" lines.
#   bash sar_summary.sh ~/lab22/W1.sa
# Columns are found by their header names, so the script does not depend on column positions.
set -euo pipefail
f=${1:?usage: sar_summary.sh FILE.sa}
[[ -s $f ]] || { echo "ERROR: $f is missing or empty" >&2; exit 1; }

# avg OPTIONS... : print "column=value" for every column of the "Average:" line(s) of one sar report.
avg() {
  LC_ALL=C sar "$@" -f "$f" 2>/dev/null | awk '
    /%user|pswpin|%util|runq-sz|kbmemfree|rxkB/ && !hdr { for (i = 1; i <= NF; i++) name[i] = $i; hdr = 1; next }
    /^Average:/ && hdr { for (i = 2; i <= NF; i++) if (name[i] != "") print name[i] "=" $i }'
}

cpu=$(avg -u)
user=$(sed -n 's/^%user=//p' <<<"$cpu"); nice=$(sed -n 's/^%nice=//p' <<<"$cpu")
sys=$(sed -n 's/^%system=//p' <<<"$cpu"); iowait=$(sed -n 's/^%iowait=//p' <<<"$cpu")
steal=$(sed -n 's/^%steal=//p' <<<"$cpu"); idle=$(sed -n 's/^%idle=//p' <<<"$cpu")
swap=$(avg -W)
pin=$(sed -n 's/^pswpin\/s=//p' <<<"$swap"); pout=$(sed -n 's/^pswpout\/s=//p' <<<"$swap")
runq=$(avg -q | sed -n 's/^runq-sz=//p' | head -n 1)
memused=$(avg -r | sed -n 's/^%memused=//p' | head -n 1)
# %util of the busiest real disk (loop devices excluded)
util=$(LC_ALL=C sar -d -p -f "$f" 2>/dev/null | awk '
  /%util/ && !c { for (i = 1; i <= NF; i++) { if ($i == "%util") c = i; if ($i == "DEV") d = i } next }
  /^Average:/ && c && $d !~ /^loop/ { if ($c + 0 > m) m = $c + 0 } END { printf "%.2f", m + 0 }')

printf 'user=%s\nnice=%s\nsystem=%s\niowait=%s\nsteal=%s\nidle=%s\n' "$user" "$nice" "$sys" "$iowait" "$steal" "$idle"
printf 'busy=%s\n' "$(awk -v u="$user" -v n="$nice" -v s="$sys" 'BEGIN { printf "%.2f", u + n + s }')"
printf 'runq=%s\nmemused=%s\npswpin=%s\npswpout=%s\nmaxutil=%s\n' "$runq" "$memused" "$pin" "$pout" "$util"
