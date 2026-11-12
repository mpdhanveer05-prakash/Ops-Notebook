#!/usr/bin/env bash
# welcome-letters.sh CUSTOMERS OUTDIR - write one welcome letter per customer name
customers=$1
out=$2
mkdir -p $out
for name in $(cat $customers); do
  echo "Dear $name, welcome to Brewbase." > $out/${name// /_}.txt
done
echo "welcome-letters: done"
