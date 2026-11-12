# C06-L16 Practical assignment: reference solution

Open only after you have a complete answer of your own.

**Verification status:** both scripts pass `bash -n` and ShellCheck; the YAML files load with PyYAML. yq was not available on the authoring machine, so the outputs below follow yq v4's documented merge rules and have not been produced by running yq - check them on ubu1 after LAB16's `setup.sh` has installed yq.

## base.yaml

```yaml
# orders-api settings shared by every environment
log_level: info
replicas: 2
features:
  seasonal_menu: true
  loyalty_points: false
  mobile_preorder: true
allowed_origins:
  - https://brewbase.example.com
  - https://admin.brewbase.example.com
```

## staging.yaml

```yaml
# staging: verbose logs, try loyalty points before production
log_level: debug
features:
  loyalty_points: true
```

## prod.yaml

```yaml
replicas: 4
allowed_origins:
  - https://shop.brewbase.example.com
```

## render.sh

```bash
#!/usr/bin/env bash
# render.sh ENV - print the orders-api configuration for an environment: base.yaml merged with ENV.yaml
# Lists are appended (*+), so an overlay adds origins instead of replacing them.
# Exit: 0 printed, 2 unknown environment or wrong yq
set -euo pipefail
yq --version 2>/dev/null | grep -q 'mikefarah.*v4' || { echo "needs mikefarah yq v4" >&2; exit 2; }
case ${1:-} in
  staging|prod) env=$1 ;;
  *) echo "usage: $0 staging|prod" >&2; exit 2 ;;
esac
cd "$(dirname "${BASH_SOURCE[0]}")"
# shellcheck disable=SC2016  # $f is a yq variable, not a shell one
yq eval-all '. as $f ireduce ({}; . *+ $f)' base.yaml "$env.yaml"
```

Expected `./render.sh prod` (derived from yq's merge rules, not yet run):

```yaml
# orders-api settings shared by every environment
log_level: info
replicas: 4
features:
  seasonal_menu: true
  loyalty_points: false
  mobile_preorder: true
allowed_origins:
  - https://brewbase.example.com
  - https://admin.brewbase.example.com
  - https://shop.brewbase.example.com
```

The overlay wins for scalars (`replicas: 4`), the `features` map is unchanged, and `allowed_origins` lists the two base origins followed by `https://shop.brewbase.example.com` because `*+` appends arrays. With plain `*` the list would contain only the shop origin.

## set-flag.sh

```bash
#!/usr/bin/env bash
# set-flag.sh ENV FLAG true|false - set features.FLAG in ENV.yaml (in place, comments kept)
# Exit: 0 set, 1 unknown flag, 2 usage error or wrong yq
set -euo pipefail
yq --version 2>/dev/null | grep -q 'mikefarah.*v4' || { echo "needs mikefarah yq v4" >&2; exit 2; }
(( $# == 3 )) && [[ $1 =~ ^(staging|prod)$ && $3 =~ ^(true|false)$ ]] \
  || { echo "usage: $0 staging|prod FLAG true|false" >&2; exit 2; }
cd "$(dirname "${BASH_SOURCE[0]}")"
export FLAG=$2 VALUE=$3
# Only flags that exist in base.yaml may be set.
[[ $(yq '.features | has(strenv(FLAG))' base.yaml) == true ]] || { echo "unknown flag: $FLAG" >&2; exit 1; }
# env() parses "true"/"false" as booleans; strenv() would store the strings "true"/"false".
yq -i '.features[strenv(FLAG)] = env(VALUE)' "$1.yaml"
```

## Marking notes

- `*+` (or an explicit list concatenation) is required for the origins criterion.
- The flag check must look at `base.yaml`, not at the overlay (a flag may be absent from the overlay).
- `env(VALUE)` stores a boolean; `strenv(VALUE)` would store the string `"true"` - accept it only if the learner notices and explains the difference.
- Interpolating `$2` into the yq expression fails the task.
