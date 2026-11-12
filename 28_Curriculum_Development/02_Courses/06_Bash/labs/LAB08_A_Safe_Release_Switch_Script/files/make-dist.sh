#!/usr/bin/env bash
# make-dist.sh DIST ROOT - build release archives 1.0.0, 1.1.0 and 1.2.0 in DIST and a release layout in ROOT
# (releases/1.0.0 installed, current -> releases/1.0.0), as in C02-LAB05's /srv/brewbase-web.
set -euo pipefail
dist=${1:?usage: make-dist.sh DIST ROOT}
root=${2:?usage: make-dist.sh DIST ROOT}
mkdir -p "$dist" "$root/releases"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
for v in 1.0.0 1.1.0 1.2.0; do
  mkdir -p "$work/$v/static"
  printf '<!doctype html><title>Brewbase</title><p>Brewbase web %s</p>\n' "$v" >"$work/$v/index.html"
  printf 'body { font-family: sans-serif; }\n' >"$work/$v/static/site.css"
  tar -czf "$dist/brewbase-web-$v.tar.gz" -C "$work/$v" .
done
if [[ ! -e $root/current ]]; then
  mkdir -p "$root/releases/1.0.0"
  tar -xzf "$dist/brewbase-web-1.0.0.tar.gz" -C "$root/releases/1.0.0"
  printf 'BB_VERSION=1.0.0\n' >"$root/releases/1.0.0/config.env"
  ln -s releases/1.0.0 "$root/current"
fi
