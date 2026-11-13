#!/usr/bin/env bash
# C16-LAB17 check: at least 8 of the 10 weaknesses found (right file, a severity, plausible fix) and the backup
# protected by envelope encryption that decrypts back to the original.
#   bash check.sh            check ~/c16-lab17
#   bash check.sh --cleaned  confirm cleanup removed it
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB17_DIR:-$HOME/c16-lab17}
py=${PYTHON:-python3}
command -v "$py" >/dev/null 2>&1 || py=python
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $base ]]; then fail "$base still exists"; else pass "$base is gone"; fi
  exit $((fails > 0))
fi
[[ -d $base ]] || { echo "FAIL no lab folder at $base (run setup.sh)"; exit 1; }
cd "$base"

# 1. findings
cat > .score.py <<'PY'
import csv, json, re, sys
key = json.load(open(sys.argv[2]))
hints = {
 "public-bucket": r"private|block public|public access|role|signed|presign",
 "unencrypted-backup": r"encrypt|key|kms",
 "leaked-secret": r"secret|rotate|vault|manager|environment|remove|git",
 "open-db-port": r"subnet|private|10\.30|restrict|security group|only",
 "open-admin-port": r"vpn|bastion|session|restrict|source|range|cidr|ip",
 "over-privileged-role": r"least|specific|narrow|only the|replace|scope",
 "stale-access-key": r"federat|short|temporary|rotate|delete|oidc|role",
 "metadata-v1": r"v2|token|session|imds|require",
 "logging-disabled": r"enable|audit|trail|log",
 "no-tls": r"redirect|443|https|tls|encrypt",
}
found = set()
for r in csv.DictReader(open(sys.argv[1], encoding="utf-8")):
    w = (r.get("weakness") or "").strip()
    sev = (r.get("severity") or "").strip().lower()
    fix = (r.get("fix") or "").strip()
    if w in key and (r.get("file") or "").strip() == key[w] and sev in ("critical", "high", "medium", "low") \
       and len(fix) >= 15 and re.search(hints[w], fix, re.I):
        found.add(w)
print(len(found))
PY
if [[ -f findings.csv ]]; then
  n=$("$py" .score.py findings.csv "$here/files/bundle/answer_key.json")
  if [[ $n -ge 8 ]]; then pass "findings.csv: $n of 10 weaknesses found with the right file, a severity and a plausible fix"; else fail "findings.csv: only $n of 10 weaknesses correct (need 8)"; fi
else
  fail "findings.csv is missing (columns: file,weakness,severity,fix)"
fi
rm -f .score.py

# 2. envelope encryption
for f in backup.dump.enc data.key.enc kms/master.key; do
  if [[ -s $f ]]; then pass "$f exists"; else fail "$f missing"; fi
done
if [[ -e data.key ]]; then fail "plaintext data.key is still on disk (only the wrapped data.key.enc should remain)"; else pass "no plaintext data key on disk"; fi
if [[ -s backup.dump.enc ]] && grep -aq "customer-" backup.dump.enc; then fail "backup.dump.enc still contains plaintext"; else pass "ciphertext contains no plaintext marker"; fi
if [[ -s backup.dump.enc && -s data.key.enc && -s kms/master.key ]]; then
  tmp=.verify; rm -rf "$tmp"; mkdir -p "$tmp"
  if openssl enc -d -aes-256-cbc -pbkdf2 -in data.key.enc -out "$tmp/data.key" -pass file:kms/master.key 2>/dev/null &&
     openssl enc -d -aes-256-cbc -pbkdf2 -in backup.dump.enc -out "$tmp/backup.dump" -pass file:"$tmp/data.key" 2>/dev/null; then
    if command -v sha256sum >/dev/null 2>&1; then got=$(sha256sum "$tmp/backup.dump" | cut -d' ' -f1); else got=$(shasum -a 256 "$tmp/backup.dump" | cut -d' ' -f1); fi
    if [[ $got == "$(cat .backup.sha256)" ]]; then pass "unwrap data key with master key, decrypt: matches the original backup"; else fail "decrypted backup differs from the original"; fi
  else
    fail "could not unwrap the data key and decrypt the backup (wrong key or options?)"
  fi
  rm -rf "$tmp"
fi
exit $((fails > 0))
