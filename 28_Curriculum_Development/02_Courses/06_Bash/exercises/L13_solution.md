# C06-L13 Practical assignment: reference solution

Open only after you have a complete answer of your own.

## The faults in the original

1. **grep status 1 under `pipefail`:** on a day without errors `grep` exits 1, the pipeline fails, `set -e` ends the script with status 1 and cron reports a failure.
2. **CRLF lines:** messages from the Windows service end in `\r`, so `db timeout` and `db timeout\r` are counted as two different messages.
3. **Tabs:** `cut -d' ' -f4-` splits on single spaces only; a message containing a tab keeps it, and lines where fields are tab-separated put the message in the wrong field.
4. **Locale:** cron and the terminal may use different locales, so `sort`/`uniq -c` order (and the "top five" for ties) can differ.
5. **Minor:** `\s` is a GNU extension to ERE (not portable to BSD/macOS grep); the hard-coded log path makes the script untestable; `head` can close the pipe early, which under `pipefail` occasionally turns into status 141 on very large inputs.

## digest.sh

Checked with `bash -n` and ShellCheck (no findings) and run on the samples below with GNU tools; outputs are from that run.

```bash
#!/usr/bin/env bash
# digest.sh - print the five most frequent ERROR messages in a Brewbase app log
# Usage: digest.sh LOGFILE     Exit: 0 digest printed (or "no errors today"), 2 usage error
set -euo pipefail
export LC_ALL=C                                   # same counts and order in any environment

if (( $# != 1 )) || [[ ! -r $1 ]]; then
  echo "usage: $0 LOGFILE   (readable log file)" >&2
  exit 2
fi

# Normalise first: drop CRs, turn tabs into spaces. Then keep lines whose 2nd field is ERROR
# and print the message (field 4 onwards). awk never fails on "no match", unlike grep.
digest=$(tr -d '\r' < "$1" | tr '\t' ' ' \
  | awk '$2 == "ERROR" { $1 = $2 = $3 = ""; sub(/^ +/, ""); print }' \
  | sort | uniq -c | sort -k1,1nr -k2 | head -n 5)

if [[ -z $digest ]]; then
  echo "no errors today"
else
  printf '%s\n' "$digest"
fi
```

## Samples and results

`samples/crlf.log` (two CRLF lines, one LF line, one message with a tab):

```text
      2 db timeout
      1 payment gateway 502
```

`samples/quiet.log` (no ERROR lines): `no errors today`, exit 0.

`samples/case.log` (`Cache miss`, `cache miss\r`, `cache miss`):

```text
      2 cache miss
      1 Cache miss
```

The CR variant is merged with the plain one; different capitalisation stays separate (the task did not ask to fold case - accept either if explained). The output is identical with `LC_ALL=en_US.UTF-8` because the script exports `LC_ALL=C` itself.

Comparison loop (expected outputs saved as `samples/NAME.expected`):

```bash
for f in samples/*.log; do
  if diff <(bash digest.sh "$f") "${f%.log}.expected" > /dev/null; then echo "ok   $f"; else echo "FAIL $f"; fi
done
```

## Marking notes

- Award the "quiet day" criterion only if the script exits 0 with the message; `|| true` on the whole pipeline is acceptable if the learner can explain what it hides.
- Any correct CR handling (`tr -d '\r'`, `sed 's/\r$//'`, awk `sub`) is fine; it must happen before counting.
