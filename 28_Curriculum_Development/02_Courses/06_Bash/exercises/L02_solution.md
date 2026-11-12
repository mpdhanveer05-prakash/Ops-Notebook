# C06-L02 Practical assignment: reference solution

Open only after you have a complete answer of your own. This is one good answer; yours may be organised differently.

Checked with `bash -n` and ShellCheck 0.11.0 (no findings) and run in Git Bash (Bash 5.3) on the author's workstation; the outputs below come from that run.

## service-table.sh

```bash
#!/usr/bin/env bash
# service-table.sh - print a table of Brewbase services and ports for one environment.
# Usage:   BB_ENV=staging service-table.sh NAME=PORT ...
# Env:     BB_ENV (required), BB_DOMAIN (default brewbase.test), BB_PREFIX (optional, e.g. "eu-")
# Exit status: 0 = table printed, 2 = usage or invalid argument
: "${BB_ENV:?BB_ENV must be set (for example BB_ENV=staging)}"
domain=${BB_DOMAIN:-brewbase.test}
prefix=${BB_PREFIX:-}

if (($# == 0)); then
  printf 'usage: BB_ENV=ENV %s NAME=PORT ...\n' "${0##*/}" >&2
  exit 2
fi

declare -A ports=()
for pair in "$@"; do
  name=${pair%%=*}
  port=${pair#*=}
  if [[ $pair != *=* || -z $name || ! $port =~ ^[0-9]+$ ]] || ((10#$port < 1 || 10#$port > 65535)); then
    printf 'invalid argument: %q (expected NAME=PORT, port 1-65535)\n' "$pair" >&2
    exit 2
  fi
  ports[${name,,}]=$((10#$port))
done

printf '%-10s %5s  %s\n' SERVICE PORT URL
mapfile -t names < <(printf '%s\n' "${!ports[@]}" | sort)
for name in "${names[@]}"; do
  printf '%-10s %5d  %s\n' "$name" "${ports[$name]}" "http://${prefix}${name}.${BB_ENV}.${domain}:${ports[$name]}/"
done
printf '%d service(s) in %s\n' "${#names[@]}" "${BB_ENV^^}"
```

## Sample runs

```text
$ BB_ENV=staging ./service-table.sh Web=80 orders=08080 ssh=22
SERVICE     PORT  URL
orders      8080  http://orders.staging.brewbase.test:8080/
ssh           22  http://ssh.staging.brewbase.test:22/
web           80  http://web.staging.brewbase.test:80/
3 service(s) in STAGING

$ ./service-table.sh a=1; echo "rc=$?"
./service-table.sh: line 6: BB_ENV: BB_ENV must be set (for example BB_ENV=staging)
rc=1

$ BB_ENV=x ./service-table.sh "bad port=abc"; echo "rc=$?"
invalid argument: bad\ port=abc (expected NAME=PORT, port 1-65535)
rc=2

$ BB_ENV=dev ./service-table.sh web=99999; echo "rc=$?"
invalid argument: web=99999 (expected NAME=PORT, port 1-65535)
rc=2
```

## Notes

- `ports[${name,,}]=$((10#$port))` stores the port as a plain decimal number, so `08080` is printed as `8080`.
- The validation is one `if` with `||`; the arithmetic test is evaluated only when the regular expression already proved the port is digits, because `||` stops at the first true condition.
- `%q` shows the bad argument with its space escaped, so the reader can see exactly what was passed.

## Marking notes

| Criterion | Marks |
|---|---|
| Required/optional environment handling with `${:?}` and `${:-}` | 2 |
| Parameter expansion for `NAME=PORT`, correct validation incl. leading zeros | 3 |
| Associative array, sorted aligned table, summary in upper case | 3 |
| Usage and exit statuses | 1 |
| ShellCheck clean | 1 |
