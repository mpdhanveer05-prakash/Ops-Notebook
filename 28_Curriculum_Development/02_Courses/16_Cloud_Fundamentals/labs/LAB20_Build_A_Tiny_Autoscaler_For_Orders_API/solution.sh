#!/usr/bin/env bash
# C16-LAB20 solution: install the reference autoscaler, run the load test, write the explanation.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
base=${C16_LAB20_DIR:-$HOME/c16-lab20}
cp "$here/files/autoscaler_reference.py" "$base/autoscaler.py"
bash "$base/run_test.sh"
cat >"$base/explanation.txt" <<'TXT'
My loop reads the load balancer's average latency, adds or removes one replica, waits a cooldown after every change,
and keeps the count between 2 and 6. In AWS the managed replacement is an EC2 Auto Scaling group with a target-tracking
policy; in Azure it is a Virtual Machine Scale Set with autoscale rules; in Google Cloud it is an autoscaled managed
instance group. The service also handles the parts my script skips: health replacement, spreading across zones,
instance warm-up, draining through the load balancer, and billing for only the instances that run.
TXT
