#!/usr/bin/env bash
# C06-LAB16 reference solution: install bump.sh in ~/c06-lab16 and run it on the repository.
set -euo pipefail
cd "$HOME/c06-lab16"
cat > bump.sh <<'EOF'
#!/usr/bin/env bash
# bump.sh - bump the orders-api image tag, drop the obsolete Compose "version" key and move GitHub
# actions to the majors listed in action-majors.yaml, across a repository of YAML files.
# All edits happen on a copy; the repository is changed only if every file still validates.
# Usage: bump.sh REPO_DIR NEW_TAG [MAJORS_FILE]
# Exit: 0 changed (or nothing to change), 1 validation failed - nothing written, 2 usage error
set -euo pipefail
(( $# >= 2 )) || { echo "usage: $0 REPO_DIR NEW_TAG [MAJORS_FILE]" >&2; exit 2; }
repo=${1%/} tag=$2 majors=${3:-action-majors.yaml}
[[ -d $repo && -r $majors ]] || { echo "no repository $repo or no $majors" >&2; exit 2; }
[[ $tag =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "tag must look like 1.5.0" >&2; exit 2; }
yq --version | grep -q 'mikefarah.*v4' || { echo "needs mikefarah yq v4 (found: $(yq --version))" >&2; exit 2; }

validate() {   # validate DIR - every YAML file must parse with yq and pass yamllint (relaxed)
  local f ok=0
  while IFS= read -r -d '' f; do
    if ! yq 'true' "$f" > /dev/null 2>&1; then echo "invalid YAML: ${f#"$1"/}" >&2; ok=1; continue; fi
    if ! yamllint -d '{extends: relaxed, rules: {line-length: disable}}' "$f" > /dev/null; then
      echo "yamllint errors: ${f#"$1"/}" >&2; ok=1
    fi
  done < <(find "$1" -type f \( -name '*.yaml' -o -name '*.yml' \) -print0)
  return "$ok"
}

validate "$repo" || { echo "repository does not validate before the change - nothing written" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp -a "$repo/." "$work/"

export TAG=$tag
while IFS= read -r -d '' f; do
  # 1. every key named image whose value is an orders-api reference
  yq -i '(.. | select(key == "image") | select(tag == "!!str") | select(test("^brewbase/orders-api:"))) |= "brewbase/orders-api:" + strenv(TAG)' "$f"
done < <(find "$work" -type f \( -name '*.yaml' -o -name '*.yml' \) -print0)

# 2. Compose files: the top-level version key is obsolete (DEP-29)
while IFS= read -r -d '' f; do
  yq -i 'del(.version)' "$f"
done < <(find "$work" -maxdepth 1 -type f \( -name 'compose*.yaml' -o -name 'compose*.yml' -o -name 'docker-compose*.y*ml' \) -print0)

# 3. GitHub actions to the majors in the mapping file (DEP-38)
if [[ -d $work/.github/workflows ]]; then
  while IFS=$'\t' read -r action major; do
    export ACTION=$action MAJOR=$major
    for f in "$work"/.github/workflows/*.y*ml; do
      yq -i '(.. | select(key == "uses") | select(tag == "!!str") | select(test("^" + strenv(ACTION) + "@"))) |= strenv(ACTION) + "@" + strenv(MAJOR)' "$f"
    done
  done < <(yq -r 'to_entries[] | [.key, .value] | @tsv' "$majors")
fi

validate "$work" || { echo "validation failed after the edit - nothing written" >&2; exit 1; }

# Copy back only files that changed, so untouched files keep their timestamps.
changed=0
while IFS= read -r -d '' f; do
  rel=${f#"$work"/}
  if ! cmp -s "$f" "$repo/$rel"; then cp "$f" "$repo/$rel"; echo "updated $rel"; changed=$((changed + 1)); fi
done < <(find "$work" -type f -print0)
echo "$changed file(s) updated"
EOF
chmod +x bump.sh
./bump.sh repo 1.5.0
