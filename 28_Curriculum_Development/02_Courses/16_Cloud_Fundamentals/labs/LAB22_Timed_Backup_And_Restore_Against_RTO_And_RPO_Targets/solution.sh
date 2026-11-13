#!/usr/bin/env bash
# C16-LAB22 solution: BIA, targets, a schedule that meets them, both scenarios, the strategy table and the runbook.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB22_DIR:-$HOME/c16-lab22}
source "$here/files/common.sh"
[[ -d $base ]] || { echo "run setup.sh first" >&2; exit 1; }
cat >"$base/bia.csv" <<'CSV'
service,tier,rto_min,rpo_min,reason
orders-db,1,90,5,Every lost order is a lost sale and an angry customer; shops cannot trade without it
orders-api,1,90,5,Order taking stops completely; about 100000 INR of sales per open hour
inventory-api,2,240,60,Shops can sell for hours on stale stock figures; staff correct it by hand
web-menu,2,240,60,A static menu can be served from a cached copy
notifications-worker,3,1440,240,Messages can arrive late without losing sales
reporting,3,1440,1440,Managers can wait until tomorrow; data can be rebuilt from orders
CSV
echo '{"base_backup_every_s": 3600, "wal_ship_every_s": 60}' >"$base/schedule.json"
echo '{"rto_minutes": 90, "rpo_minutes": 5}' >"$base/targets.json"
echo '{"detect_min": 5, "decide_min": 10, "provision_min": 20, "validate_min": 10}' >"$base/runbook.json"
cat >"$base/strategies.csv" <<'CSV'
scenario,strategy,cost_percent_of_production,reason
S1 shop ordering (RTO 30 min RPO 5 min),warm-standby,50,Only a scaled-down running copy can recover in 15 minutes with a 5 minute loss; pilot light needs 60 minutes
S2 manager reporting (RTO 24 h RPO 24 h),backup-and-restore,7,Daily backups and a restore the next day meet the targets at the lowest cost
S3 loyalty ledger (RTO 4 h RPO 15 min),pilot-light,20,Backup and restore loses up to an hour of data; the always-on database copy keeps the loss under 15 minutes
CSV
bash "$base/run.sh" volume-loss
bash "$base/run.sh" bad-delete 8999.5
cat >"$base/runbook.md" <<'MD'
# Runbook: loss of the orders database volume

## Trigger
The orders database and its replica are unreachable and the cloud console shows the volume group deleted or failed.
Declared by the on-call engineer after two independent checks (monitoring and a direct connection attempt).

## Steps
1. Declare the incident, open the channel, start the clock (detect plus decide: 15 minutes budgeted).
2. Create a new database host in a healthy zone from code (provision: 20 minutes budgeted).
3. Fetch the newest base backup from the object store and unpack it (timed in the lab: see Measured results).
4. Replay the shipped log segments up to the end of the archive (timed in the lab).
5. Validate: row counts against the last known value, place a test order, check the newest order timestamp (10 minutes).
6. Repoint orders-api and announce recovery.

## Measured results
In the model the restore used the newest base backup and replayed the shipped log. The measured data loss (RPO) came
from the 60 second shipping interval; the restore of the lab database took a fraction of a second, which I extrapolated
to a 50 GB production database at an assumed 100 MB/s, giving the RTO estimate in report_volume_loss.json.
A point in time restore to just before the bad delete recovered every order, while the replica had copied the delete.

## Gaps
The model assumes the log archive itself survives and that the new host starts instantly after provisioning. Real
numbers need a real restore test: I have not run PostgreSQL here. The next test should restore into a clean account
and record real timings, and test that the backup bucket cannot be deleted by the same credentials that run production.
MD
echo "solution files written"
