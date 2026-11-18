# C15-LAB17: Install platform add-ons with Helm

## Objective

Install metrics-server (classic repository) and Envoy Gateway (OCI registry) with Helm 4, override values with layered files, upgrade, roll back, inspect release history and stored manifests, and correctly predict the effective values for three override combinations.

## Environment and cost

Free. Linux with Docker Engine and internet access, about 3 GB free RAM. Time: 60-75 minutes. Single-node kind cluster `c15-lab17`.

## Prerequisites

C15-L17 and C15-L16.

## Tools and versions

kind v0.33.0 (node `kindest/node:v1.37.0`, digest pinned in `files/lib.sh`), kubectl v1.37.2, Helm v4.3.2, metrics-server chart 3.14.0, Envoy Gateway chart v1.10.0 (`oci://docker.io/envoyproxy/gateway-helm`).

> Authoring note: written without Docker or Helm; **not run**. Only `bash -n` and YAML parsing were run. The syllabus names the RabbitMQ Cluster Operator for the OCI chart; no official upstream chart could be verified, so Envoy Gateway is used and the operator becomes an evaluation task.

## What you will build

```text
metrics-server (kube-system): rev 1 install -> rev 2 upgrade (values-prod) -> rev 3 rollback to 1
eg (envoy-gateway-system): installed from an OCI chart
```

## Steps

1. `chmod +x *.sh && ./setup.sh`. Open `~/c15-lab17/predictions.txt`.
2. **Predict first.** `a.yaml` sets `replicas: 2`, `b.yaml` sets `replicas: 3`. Write the effective `replicas` for: (1) `-f a.yaml -f b.yaml`, (2) `-f b.yaml -f a.yaml`, (3) `-f a.yaml --set replicas=4`, as `1=<n>` lines. Then check with `helm template ms metrics-server/metrics-server --version 3.14.0 <flags> | grep replicas`.
3. `helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/ && helm repo update`; `helm show values ...` and read it.
4. Install with `-f values-base.yaml` (it adds `--kubelet-insecure-tls`, needed on kind only), pinned `--version 3.14.0`, `--wait`.
5. Upgrade with both `values-base.yaml` and `values-prod.yaml`; check `helm get values` and `helm history`.
6. `helm rollback metrics-server 1`; read `helm history` again and explain revision 3.
7. Install Envoy Gateway from OCI: `helm install eg oci://docker.io/envoyproxy/gateway-helm --version v1.10.0 -n envoy-gateway-system --create-namespace --wait`.
8. List the release Secrets (`kubectl -n kube-system get secret -l owner=helm`); `helm pull ... --untar` and read the chart.
9. Write `addons.md` (see the lesson assignment) and run `./check.sh`. (`./solution.sh` does steps 3-8 and writes the correct predictions.)

## Validation

`./check.sh`: Helm 4; both releases `deployed`; at least three metrics-server revisions with the last a rollback; release Secrets exist; `kubectl top nodes` works; each prediction equals the value from `helm template`; `addons.md` exists.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `kubectl top nodes`: metrics not available | metrics-server not ready or TLS to kubelet failing | Check pod logs; ensure `--kubelet-insecure-tls` is set (kind only) |
| `helm install` times out | Image pulls slow | Increase `--timeout`; inspect pods |
| `Error: failed to download` | Repo not updated | `helm repo update` |
| Prediction check fails | Misread precedence | Re-read lesson 4.4 and run `helm template` |

## Cleanup

`./cleanup.sh && ./check.sh --cleaned`

## Stretch goals

1. Install metrics-server a second time under another release name and namespace with different values.
2. `helm install ... --dry-run=server` and compare with `helm template`.
3. Inspect a release record: decode the Secret's `release` field (base64, gzip) and find your values.
