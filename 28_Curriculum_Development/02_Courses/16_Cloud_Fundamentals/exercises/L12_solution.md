# C16-L12 First real deployment: Brewbase web on a cloud VM: reference solution

Verification status: the `cleanup.sh` below was syntax-checked with `bash -n` and run on 2026-11-13 under Git Bash on Windows against a **mock** `aws` program in three situations: no tag set (exits non-zero), `DRY_RUN=1` (prints every command, deletes nothing, reports SKIP for the verification), and a mock that reports a leftover volume (prints FAIL and exits non-zero). It has **not** been run against a real AWS account, and the AWS CLI flags come from documented syntax and must be checked against current help. The prices in Part 3 are placeholders for a method, not current prices.

## Part 1: deploy.md (outline of a good answer)

```markdown
# Brewbase web VM runbook (AWS, region REGION)
Placeholders: REGION, KEY_NAME, MYIP (a /32), DOMAIN. Free-tier eligibility checked in the console on DATE (size: ...).
1. Confirm the budget alert exists (aws budgets describe-budgets --account-id ACCOUNT). Expected: the LAB04 budget is listed.
2. Create the security group with tag lab=c16-lab12 and three rules (80 and 443 from 0.0.0.0/0, 22 from MYIP). Expected: a GroupId.
3. Launch the VM with the LAB05 cloud-init file and the lab tag on instance and volume. Expected: an InstanceId; wait 1-3 minutes.
4. curl http://PUBLIC_IP/. Expected: the Brewbase page. If not: C16-L11 checklist.
5. Create the A record DOMAIN -> PUBLIC_IP (TTL 300). Expected: dig +short DOMAIN prints the address.
6. On the VM: set server_name, nginx -t, reload, certbot --nginx ..., certbot renew --dry-run. Expected: certificate deployed; dry run succeeds.
7. bash check_site.sh DOMAIN from your machine. Expected: PASS lines.
8. Run cleanup.sh. Expected: PASS lines for instances, volumes, addresses, security groups.
```

## Part 2: cleanup.sh (AWS example)

```bash
#!/usr/bin/env bash
# cleanup_lab12.sh (AWS example): delete everything tagged lab=$LAB_TAG, wait, then verify nothing remains.
# DRY_RUN=1 prints every command and deletes nothing. Exits non-zero if anything lab-tagged remains.
set -uo pipefail
: "${LAB_TAG:?set LAB_TAG, for example LAB_TAG=c16-lab12}"
DRY_RUN="${DRY_RUN:-0}"
run() { echo "+ $*"; [ "$DRY_RUN" = 1 ] && return 0; "$@"; }
q() { if [ "$DRY_RUN" = 1 ]; then echo "+ $*" >&2; return 0; fi; "$@"; }
FILTER="Name=tag:lab,Values=$LAB_TAG"

ids=$(q aws ec2 describe-instances --filters "$FILTER" Name=instance-state-name,Values=pending,running,stopping,stopped \
      --query 'Reservations[].Instances[].InstanceId' --output text)
if [ -n "$ids" ]; then
  run aws ec2 terminate-instances --instance-ids $ids
  run aws ec2 wait instance-terminated --instance-ids $ids
fi
for sg in $(q aws ec2 describe-security-groups --filters "$FILTER" --query 'SecurityGroups[].GroupId' --output text); do
  run aws ec2 delete-security-group --group-id "$sg"
done
for v in $(q aws ec2 describe-volumes --filters "$FILTER" --query 'Volumes[].VolumeId' --output text); do
  run aws ec2 delete-volume --volume-id "$v"
done

echo "--- verification (each list must be empty)"
fail=0
check() { # check LABEL COMMAND...
  local label=$1; shift
  local out; out=$(q "$@")
  if [ "$DRY_RUN" = 1 ]; then echo "SKIP $label (dry run, nothing verified)"; return 0; fi
  if [ -n "$out" ] && [ "$out" != None ]; then echo "FAIL $label still present: $out"; fail=1; else echo "PASS no $label"; fi
}
check "live instances" aws ec2 describe-instances --filters "$FILTER" Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId' --output text
check "volumes" aws ec2 describe-volumes --filters "$FILTER" --query 'Volumes[].VolumeId' --output text
check "elastic addresses" aws ec2 describe-addresses --query 'Addresses[].PublicIp' --output text
check "security groups" aws ec2 describe-security-groups --filters "$FILTER" --query 'SecurityGroups[].GroupId' --output text
exit $fail
```

Usage: `LAB_TAG=c16-lab12 DRY_RUN=1 bash cleanup.sh` first, read the commands, then run it without `DRY_RUN`. For Azure the equivalent is a resource group delete followed by `az group exists`; for Google Cloud, delete the instance and the firewall rules by name and list disks and addresses by label.

## Part 3: cost-note.md (method, with placeholder prices)

| Item | Unit price (look up today, cite URL and date) | Quantity per month | Monthly cost |
|---|---|---|---|
| Small VM compute | P1 per hour (zero while inside a free allowance) | 730 hours | 730 x P1 |
| Boot disk, 8 GB | P2 per GB-month | 8 | 8 x P2 |
| Public IPv4 address | for example 0.005 per hour if that is what the page says | 730 hours | 3.65 at that price |
| Data transfer out | P3 per GB after the free allowance | 1 GB | 1 x P3 |

Budget thresholds: 50, 80 and 100 percent of a USD 5 monthly budget, as in LAB04; a forgotten lab of the order of USD 3-10 per month would pass the 50 percent threshold within days.

## Part 4: next-steps.md (what Terraform would own)

Security group and its three rules; instance with user-data; root volume (delete-on-termination set explicitly); DNS record; the tag set as a shared variable (default tags); outputs for the public address and name. Also note what Terraform must not hold: the SSH private key and any token.

## Marking notes

- Full marks need: a cleanup script that deletes by tag, verifies, and fails on leftovers; a dry-run mode that deletes nothing; no secrets; arithmetic that adds up with cited prices.
- Common errors: a script that reports success because the query was wrong (test with a deliberately leftover resource); using `0.0.0.0/0` for SSH; deleting by name only and missing the disk; prices copied from memory.
- A learner who ran no real cloud lab may write the walkthrough version; accept it if it is labelled as such and the commands are plausible and hedged.
