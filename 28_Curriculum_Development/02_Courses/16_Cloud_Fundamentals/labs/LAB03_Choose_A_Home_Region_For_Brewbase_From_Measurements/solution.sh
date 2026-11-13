#!/usr/bin/env bash
# C16-LAB03 reference solution: measures, then writes region notes and a decision from the data.
# Price and service-availability facts are NOT fetched (that is the manual part of the lab): the
# solution marks them "unverified" so the file shape is right; a learner must look them up.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab03}"
MY_LOCATION="${MY_LOCATION:-Pune}"
export LAB_DIR MY_LOCATION
bash "$HERE/setup.sh" > /dev/null
bash "$HERE/measure.sh"

TODAY="$(date +%Y-%m-%d)"
{
  echo "provider,region,residency_in_india,postgres_available,containers_available,object_storage_available,price_note,checked_date,source_url"
  tail -n +2 "$LAB_DIR/endpoints.csv" | tr -d '\r' | while IFS=, read -r p r loc india url; do
    echo "$p,$r,$india,unverified,unverified,unverified,see provider pricing page (not fetched by the script),$TODAY,https://example.invalid/look-up-the-provider-pricing-page"
  done
} > "$LAB_DIR/region_notes.csv"

# Choose the two in-India regions with the lowest medians: first = primary, second (different location) = backup.
SORTED="$(tail -n +2 "$LAB_DIR/measurements.csv" | tr -d '\r' | awk -F, '$4 == "yes" && $6 ~ /^[0-9]+$/ { print $6 "," $2 "," $3 "," $1 }' | sort -n)"
PRIMARY="$(echo "$SORTED" | sed -n 1p)"
PRI_REGION="$(echo "$PRIMARY" | cut -d, -f2)"; PRI_MS="$(echo "$PRIMARY" | cut -d, -f1)"; PRI_LOC="$(echo "$PRIMARY" | cut -d, -f3)"
BACKUP="$(echo "$SORTED" | awk -F, -v loc="$PRI_LOC" '$3 != loc' | sed -n 1p)"
BAK_REGION="$(echo "$BACKUP" | cut -d, -f2)"; BAK_MS="$(echo "$BACKUP" | cut -d, -f1)"; BAK_LOC="$(echo "$BACKUP" | cut -d, -f3)"

cat > "$LAB_DIR/decision.md" <<EOF
# Region decision record: Brewbase

Date: $TODAY
Measured from: $MY_LOCATION

Primary region: $PRI_REGION ($PRI_LOC)
Backup region: $BAK_REGION ($BAK_LOC)

## Evidence
Median TCP connect time over at least 5 samples from $MY_LOCATION: $PRI_REGION ${PRI_MS} ms; $BAK_REGION ${BAK_MS} ms.
Regions outside India were measured for comparison and are excluded by the residency gate.
Caveat: some provider endpoints sit behind global front doors, so near-equal medians for far-apart regions
mean the measurement shows the nearest edge, not the region. Latency is therefore only a tie-break here.
Service availability (managed PostgreSQL, container platform, object storage) and prices are marked
unverified in region_notes.csv because this reference run does not browse provider pages; a real
decision must record them with the page and date.

## Reasoning
Gate 1, residency: Brewbase policy keeps customer data in India, so only Indian regions remain.
Gate 2, services: to be confirmed from the provider availability pages before approval.
Then latency: $PRI_REGION had the lowest median among Indian regions in this run (a weak tie-break, see caveat). The backup is in a different
city inside India ($BAK_REGION) so the loss of one region does not lose the data and the policy is kept.

## Deployment model
Public cloud with one provider: it needs no hardware and meets the residency constraint. Multi-cloud is
rejected for now because the team has two engineers and no requirement that needs a second provider.

## Risks and revisit triggers
Risk 1: a needed service is not yet available in the chosen region; revisit if the availability check fails.
Risk 2: single-sample or time-of-day bias in latency; repeat the measurements at different times.
Revisit if prices change materially, if a new Indian region opens, or if DPDP rules change.
EOF
echo "Reference solution written to $LAB_DIR"
