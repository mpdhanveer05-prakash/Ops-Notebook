# C06-L11 Practical assignment: reference solution

Open only after you have a complete answer of your own.

Checked with `bash -n` and ShellCheck (no findings) and run three times with GNU sed 4.9 on the sample below; outputs are from that run.

## set-env.sh

```bash
#!/usr/bin/env bash
# set-env.sh - set KEY=VALUE in a .env file idempotently, keeping one backup as FILE.bak.
# Usage: set-env.sh FILE KEY VALUE    Prints changed|added|unchanged. Exit: 0 ok, 2 usage error
set -euo pipefail
(( $# == 3 )) || { echo "usage: $0 FILE KEY VALUE" >&2; exit 2; }
file=$1 key=$2 value=$3
[[ -f $file && -w $file ]] || { echo "$file: not a writable file" >&2; exit 2; }
[[ $key =~ ^[A-Z_][A-Z0-9_]*$ ]] || { echo "bad key: $key" >&2; exit 2; }
[[ $value != *$'\n'* ]] || { echo "value must be one line" >&2; exit 2; }

if grep -qxF -- "$key=$value" "$file"; then
  echo unchanged
  exit 0
fi
cp -p -- "$file" "$file.bak"
if grep -q "^$key=" "$file"; then
  # Escape for an s/// replacement with | as delimiter: \ | and & are special there.
  esc=$(printf '%s' "$value" | sed -e 's/[\|&]/\\&/g')
  sed -i -E "s|^$key=.*|$key=$esc|" "$file"
  echo changed
else
  printf '%s=%s\n' "$key" "$value" >> "$file"
  echo added
fi
```

## Test

```bash
printf '# DATABASE_URL=old\nDATABASE_URL=sqlite://x\nLOG_LEVEL=info\n' > t.env
V='postgres://u:p@db/x?ssl=true&x=1|y\z w=2'
for i in 1 2 3; do
  bash set-env.sh t.env DATABASE_URL "$V"
  bash set-env.sh t.env WORKERS 4
  sha256sum < t.env | cut -c1-12
done
cat t.env
```

```text
changed
added
c209015ba9af
unchanged
unchanged
c209015ba9af
unchanged
unchanged
c209015ba9af
# DATABASE_URL=old
DATABASE_URL=postgres://u:p@db/x?ssl=true&x=1|y\z w=2
LOG_LEVEL=info
WORKERS=4
```

## Marking notes

- The commented `# DATABASE_URL=old` must survive: the key pattern is anchored with `^KEY=`.
- The escaping is the core of the task: with `|` as the delimiter, `\`, `|` and `&` must be escaped in the replacement. A solution that avoids sed for the change (for example rewriting the file with a `while read` loop) is also acceptable if it is idempotent.
- `unchanged` is detected with `grep -qxF` (whole line, fixed string) so no backup is written when nothing changes; the backup is overwritten on every real change, so exactly one exists.
- Deduct for a blind append, for a key pattern without the `=` (then `DATABASE_URL` would also match `DATABASE_URL_RO=`), or for missing exit 2 on bad input.
