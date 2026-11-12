#!/bin/bash
# C02-LAB08: the "deploy step" from complaint 5. It sets the documented orders port in the configuration file.
# Run as root: sudo /usr/local/sbin/c02-lab08-deploy
set -euo pipefail
conf=/etc/brewbase-lab08/orders.env
echo "deploy: setting ORDERS_PORT=3000 in $conf"
sed -i 's/^ORDERS_PORT=.*/ORDERS_PORT=3000/' "$conf"
echo "deploy: done"
grep '^ORDERS_PORT=' "$conf"
