# C15-L24 Autoscaling pods: reference solution and marking notes

Not run against a cluster during authoring (no Docker or kubectl available). `labs/LAB24_*/solution.sh` shows the lab flow; timings below are expectations to be confirmed on a real run.

## Reference answers

1. HPA: `minReplicas: 2`, `maxReplicas: 8`, CPU `averageUtilization: 60`, `scaleUp.policies: [{type: Pods, value: 4, periodSeconds: 30}]`, `scaleDown.stabilizationWindowSeconds: 180` with a policy of 1 Pod per 60 seconds. Expected shape of the table: replicas rise within one or two sync periods of load (15 s each) to the computed value `ceil(current * metric / 60)` capped by max, and fall one Pod per minute only after the load has been gone for at least 180 seconds (so scale-in from 8 to 2 takes about 180 s plus 6 minutes).
2. VPA: values depend on the run. A good answer quotes Lower Bound, Target and Upper Bound, proposes requests close to Target with memory headroom, and notes that a 300m CPU request for an idle stand-in is over-provisioned; it keeps `Off`.
3. Worker: after publishing 30 messages with a target of 5 per replica the desired count is `ceil(30/5) = 6`; as the queue drains the count falls (`ceil(remaining/5)`), and after the queue is empty and `cooldownPeriod` passes it reaches 0.
4. Settings that controlled timing: `scaleUp.policies` and the HPA sync period (scale-out); `stabilizationWindowSeconds` and the scale-down policy (scale-in); `pollingInterval` and `cooldownPeriod` (KEDA 0 to 1 and 1 to 0).

## Marking notes

- Credit the arithmetic with real numbers from the run, and noticing the delay from metrics-server scrape, HPA sync and Pod start.
- Common errors: keeping `spec.replicas` in the Deployment; creating an HPA and a ScaledObject for the same target; enabling VPA `Recreate` alongside a CPU HPA; judging scale-in without waiting for the window.
