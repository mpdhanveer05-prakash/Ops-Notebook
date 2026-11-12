#!/usr/bin/env bash
# C06-LAB10 reference solution: writes a complete answers.sh into ~/c06-lab10.
set -euo pipefail
cat > "$HOME/c06-lab10/answers.sh" <<'EOF'
#!/usr/bin/env bash
# answers.sh - one function per question; each prints its answer (C06-LAB10)
LOG=${LOG:-access.log}
q01() { cut -d' ' -f1 "$LOG" | sort | uniq -c | sort -rn | head -n 5; }
q02() { cut -d'"' -f3 "$LOG" | cut -d' ' -f2 | sort | uniq -c | sort -rn; }
q03() { grep -cE '" 5[0-9]{2} ' "$LOG"; }
q04() {
  join -1 2 -2 2 -a 1 -e 0 -o 0,1.1,2.1     <(cut -d: -f2 "$LOG" | sort | uniq -c)     <(grep -E '" 5[0-9]{2} ' "$LOG" | cut -d: -f2 | sort | uniq -c)
}
q05() { paste -d' ' <(grep -oE '[0-9]+\.[0-9]{3}$' "$LOG") <(cut -d'"' -f2 "$LOG" | cut -d' ' -f2) | sort -k1,1nr | head -n 5; }
q06() { grep -cF '"curl/' "$LOG"; }
q07() { cut -d' ' -f1 "$LOG" | sort -u | wc -l; }
q08() { grep -E '" 404 ' "$LOG" | cut -d'"' -f2 | cut -d' ' -f2 | sort | uniq -c | sort -rn | head -n 3; }
q09() { grep -cF '"POST /api/orders HTTP/' "$LOG"; }
q10() { cut -d'"' -f6 "$LOG" | sort | uniq -c | sort -rn | head -n 3; }
EOF
echo "wrote $HOME/c06-lab10/answers.sh"
