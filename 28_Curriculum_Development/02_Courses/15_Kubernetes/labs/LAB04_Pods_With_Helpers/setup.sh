#!/usr/bin/env bash
# C15-LAB04 setup: cluster, namespace lab04, the slow "database", the pause pod, and a starter orders-api manifest.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
WORK_DIR="${WORK_DIR:-$HOME/c15-lab04}"
CLUSTER=c15-lab04
ensure_tools
mkdir -p "$WORK_DIR"
create_cluster "$CLUSTER" "$HERE/files/kind-config.yaml"
kubectl apply -f "$HERE/files/db-and-tools.yaml"
# The request loop (files/loadloop.yaml) is started by the learner or solution.sh once orders-api exists.
cat > "$WORK_DIR/orders-api-starter.yaml" <<'YAML'
# Starter: only the main container. Add (1) an init container that waits for db:5432,
# (2) a native sidecar that tails /var/log/app/app.log, (3) a preStop hook and a grace period.
apiVersion: apps/v1
kind: Deployment
metadata:
  name: orders-api
  namespace: lab04
spec:
  replicas: 2
  selector:
    matchLabels:
      app.kubernetes.io/name: orders-api
  template:
    metadata:
      labels:
        app.kubernetes.io/name: orders-api
    spec:
      containers:
        - name: orders-api
          image: busybox:1.37.0
          command: ["sh", "-c", "mkdir -p /www; echo ok > /www/healthz; exec httpd -f -p 3000 -h /www"]
          ports:
            - name: http
              containerPort: 3000
---
apiVersion: v1
kind: Service
metadata:
  name: orders-api
  namespace: lab04
spec:
  selector:
    app.kubernetes.io/name: orders-api
  ports:
    - port: 3000
      targetPort: http
YAML
say "Ready. Edit $WORK_DIR/orders-api-starter.yaml (compare with the lesson), apply it, then start the loop: kubectl apply -f $HERE/files/loadloop.yaml"
