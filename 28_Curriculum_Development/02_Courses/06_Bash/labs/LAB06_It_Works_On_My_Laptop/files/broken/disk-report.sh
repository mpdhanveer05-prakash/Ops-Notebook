#!/usr/bin/env bash
# disk-report.sh - one-line summary of local filesystems (author: works on my laptop)
count=$(df -P | tail -n +2 | wc -l)
echo "disk-report: OK $count filesystems"
