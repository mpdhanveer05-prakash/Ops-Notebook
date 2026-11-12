# C06-L09 Practical assignment: reference solution

Open only after you have a complete answer of your own. This is one good answer; yours may be organised differently.

Checked with `bash -n` and ShellCheck (no findings) and run in Bash 5 with GNU grep against the sample files below; the outputs are from that run.

## validate-lines.sh

```bash
#!/usr/bin/env bash
# validate-lines.sh - report orders-api log lines that do not follow the expected format
# Usage: validate-lines.sh LOGFILE     Exit: 0 all valid, 1 invalid lines found, 2 usage error
set -uo pipefail

if (( $# != 1 )) || [[ ! -r $1 ]]; then
  echo "usage: $0 LOGFILE   (file must exist and be readable)" >&2
  exit 2
fi

ts='[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3}Z'
re="^$ts (INFO|WARN|ERROR) orders-api .*method=(GET|POST|PUT|DELETE) path=/[^ ]* status=[1-5][0-9]{2} latency_ms=[0-9]+ order=BB-[0-9]{6}$"

n=0 bad=0
while IFS= read -r line || [[ -n $line ]]; do
  n=$((n + 1))
  if [[ ! $line =~ $re ]]; then
    printf 'BAD %d: %s\n' "$n" "$line"
    bad=$((bad + 1))
  fi
done < "$1"

printf 'checked=%d bad=%d\n' "$n" "$bad" >&2
(( bad == 0 ))
```

## valid.samples

Edge cases on purpose: millisecond `.999`, latency `0` and `30000`, a request ID with a backslash, a path with a query string, `PUT` and `DELETE`, status `100`.

```text
2026-11-10T08:00:00.121Z INFO orders-api req=99dd251d method=GET path=/api/menu status=200 latency_ms=51 order=BB-938274
2026-11-10T08:00:02.006Z WARN orders-api req=c6cd75e9 method=POST path=/api/orders status=201 latency_ms=0 order=BB-000001
2026-11-10T23:59:59.999Z ERROR orders-api req=d11745ad method=DELETE path=/api/orders/42 status=503 latency_ms=30000 order=BB-999999
2026-11-10T08:00:03.526Z INFO orders-api method=PUT path=/ status=100 latency_ms=7 order=BB-123456
2026-11-10T08:00:03.526Z INFO orders-api req=x\y method=GET path=/api/menu?x=1 status=404 latency_ms=12 order=BB-654321
```

## invalid.samples

Each line breaks exactly one rule (in order: space instead of `T`; no milliseconds; `DEBUG`; wrong service; `PATCH`; path without `/`; status `600`; non-numeric latency; five-digit order ID; leading spaces).

```text
2026-11-10 08:00:00.121Z INFO orders-api method=GET path=/api/menu status=200 latency_ms=51 order=BB-938274
2026-11-10T08:00:00Z INFO orders-api method=GET path=/api/menu status=200 latency_ms=51 order=BB-938274
2026-11-10T08:00:00.121Z DEBUG orders-api method=GET path=/api/menu status=200 latency_ms=51 order=BB-938274
2026-11-10T08:00:00.121Z INFO menu-api method=GET path=/api/menu status=200 latency_ms=51 order=BB-938274
2026-11-10T08:00:00.121Z INFO orders-api method=PATCH path=/api/menu status=200 latency_ms=51 order=BB-938274
2026-11-10T08:00:00.121Z INFO orders-api method=GET path=api/menu status=200 latency_ms=51 order=BB-938274
2026-11-10T08:00:00.121Z INFO orders-api method=GET path=/api/menu status=600 latency_ms=51 order=BB-938274
2026-11-10T08:00:00.121Z INFO orders-api method=GET path=/api/menu status=200 latency_ms=fast order=BB-938274
2026-11-10T08:00:00.121Z INFO orders-api method=GET path=/api/menu status=200 latency_ms=51 order=BB-93827
  2026-11-10T08:00:00.121Z INFO orders-api method=GET path=/api/menu status=200 latency_ms=51 order=BB-938274
```

## Proof

```bash
bash validate-lines.sh valid.samples; echo "exit=$?"
bash validate-lines.sh invalid.samples | wc -l; echo "exit=${PIPESTATUS[0]}"
bash validate-lines.sh; echo "exit=$?"
```

```text
checked=5 bad=0
exit=0
checked=10 bad=10
10
exit=1
usage: validate-lines.sh LOGFILE   (file must exist and be readable)
exit=2
```

## Marking notes

- The regex must be anchored at both ends; without `$` a five-digit order ID followed by more text could pass, and without `^` the leading-space sample passes.
- `status=[1-5][0-9]{2}` - accept `status=[0-9]{3}` only if the learner explains why it is weaker (it lets `600` through).
- Deduct if the regex is quoted on the right of `=~`, if `read` lacks `-r` or `IFS=`, or if the summary goes to standard output (it must not mix with the BAD lines).
- Exit statuses 0/1/2 must be exactly as specified; a script that always exits 0 fails the task.
