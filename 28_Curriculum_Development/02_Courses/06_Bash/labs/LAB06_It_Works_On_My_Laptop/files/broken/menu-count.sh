#!/bin/sh
# menu-count.sh - count the items on the Brewbase menu
items=(espresso latte mocha "flat white")
if [[ ${#items[@]} -gt 0 ]]; then
  echo "menu-count: ${#items[@]} items"
fi
