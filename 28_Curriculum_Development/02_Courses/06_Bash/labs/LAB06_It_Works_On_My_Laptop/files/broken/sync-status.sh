#!/usr/bin/env bash
# sync-status.sh - report the menu sync status (uses the author's bbstat alias)
status=$(bbstat)
echo "sync-status: bbctl says $status"
