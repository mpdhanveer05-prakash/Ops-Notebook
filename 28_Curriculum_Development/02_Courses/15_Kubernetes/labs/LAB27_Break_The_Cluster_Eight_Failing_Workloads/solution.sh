#!/usr/bin/env bash
# C15-LAB27 reference solution: one fix per scenario and reference incident notes.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab27}"
kubectl config use-context kind-c15-lab27 >/dev/null
N=lab27
mkdir -p "$LAB_DIR"

kubectl -n $N set env deploy/s1 DB_HOST=db.lab27.svc                                              # S1 missing env var
kubectl -n $N set image deploy/s2 app=docker.io/library/busybox:1.36                              # S2 wrong tag
kubectl -n $N patch deploy s3 --type=json -p='[{"op":"replace","path":"/spec/template/spec/containers/0/env/0/valueFrom/secretKeyRef/key","value":"API_TOKEN"}]'   # S3 wrong key
kubectl -n $N patch deploy s4 --type=json -p='[{"op":"replace","path":"/spec/template/spec/containers/0/resources/limits/memory","value":"128Mi"}]'              # S4 OOM
kubectl -n $N patch deploy s5 --type=json -p='[{"op":"remove","path":"/spec/template/spec/nodeSelector"}]'                                                         # S5 impossible selector
kubectl -n $N patch pod s6 --type=merge -p '{"metadata":{"finalizers":null}}' || true             # S6 stuck Terminating (finalizer, no controller owns it)
kubectl -n $N create configmap s7-config --from-literal=app.conf=mode=production --dry-run=client -o yaml | kubectl apply -f -   # S7 missing ConfigMap
kubectl -n $N patch service s8 --type=merge -p '{"spec":{"selector":{"app":"s8"}}}'               # S8 selector mismatch

cat > "$LAB_DIR/incident.md" <<'NOTES'
# Incident notes

## S1
Symptom: s1 was in CrashLoopBackOff. Evidence: logs --previous said "fatal: DB_HOST is not set" and the exit code was 1. Cause: the Deployment had no DB_HOST environment variable. Fix: set the env variable on the Deployment. Prevention: a required-config check in CI and a startup test that runs the container with the manifest's environment.

## S2
Symptom: s2 was in ImagePullBackOff. Evidence: the event said manifest not found for busybox:1.36.99-missing. Cause: the image tag does not exist. Fix: use the existing tag busybox:1.36. Prevention: pin tags that CI has verified and pull-test images in the pipeline.

## S3
Symptom: s3 showed CreateContainerConfigError with no logs. Evidence: the event said couldn't find key API_KEY in Secret lab27/s3-secret. Cause: the secretKeyRef names a key that the Secret does not have (the Secret holds API_TOKEN). Fix: point the secretKeyRef at the key API_TOKEN. Prevention: validate Secret keys in CI and render manifests against a staging Secret.

## S4
Symptom: s4 restarted repeatedly. Evidence: describe showed Last State Terminated, Reason OOMKilled, exit code 137, with a 16Mi memory limit. Cause: the process needs about 30 MB so the kernel killed it at the limit. Fix: raise the memory limit to 128Mi. Prevention: size limits from measurement and alert on OOM kills and restarts.

## S5
Symptom: s5 was Pending with no node assigned. Evidence: the FailedScheduling event said no node matched the Pod's node selector disktype=ssd. Cause: the Deployment's nodeSelector requires a label no node has. Fix: remove the nodeSelector (or label a node deliberately). Prevention: review placement constraints and alert on Pods Pending for more than five minutes.

## S6
Symptom: pod s6 stayed in Terminating. Evidence: the metadata had a deletion timestamp and the finalizer lab.brewbase.dev/hold, and no controller owns that finalizer. Cause: the finalizer blocked deletion, so the object was never removed. Fix: after confirming nothing needs its clean-up, patch the finalizers to null. Prevention: owners of finalizers must be monitored and removed finalizers documented.

## S7
Symptom: s7 was stuck in ContainerCreating. Evidence: events showed FailedMount because configmap s7-config was not found. Cause: the Deployment mounts a ConfigMap volume that does not exist. Fix: create the ConfigMap s7-config. Prevention: ship the ConfigMap with the Deployment in the same chart or overlay.

## S8
Symptom: s8 Pods were Running and Ready but the Service had no traffic. Evidence: the EndpointSlice had no endpoints because the Service selector app=s8-web matches no Pod labelled app=s8. Cause: a label mismatch between the Service selector and the Pod template. Fix: change the Service selector to app=s8. Prevention: generate selectors from shared labels and test the Service in CI with a request.
NOTES
echo "Solution applied. Run check.sh."
