#!/usr/bin/env bash
# C15-LAB09 solution: creates the cluster, deploys Brewbase, and creates all required Services.
# AUTHORING NOTE: written without Docker and not run end to end. Syntax-checked only (bash -n).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
WORK_DIR="${WORK_DIR:-$HOME/c15-lab09}"
CLUSTER="${CLUSTER:-c15-lab09}"

ensure_tools

say "=== Step 1: create cluster ==="
bash "$HERE/setup.sh"
create_cluster "$CLUSTER" "$WORK_DIR/kind-config.yaml"

say "=== Step 2: deploy Brewbase ==="
kubectl apply -f "$WORK_DIR/brewbase/"
kubectl rollout status deploy -n brewbase --timeout=120s

say "=== Step 3: create ClusterIP Services ==="
# orders-api
kubectl -n brewbase apply -f - <<'EOF'
apiVersion: v1
kind: Service
metadata:
  name: orders-api
  namespace: brewbase
spec:
  selector:
    app.kubernetes.io/name: orders-api
  ports:
  - port: 3000
    targetPort: 3000
    protocol: TCP
  type: ClusterIP
EOF

# inventory-api
kubectl -n brewbase apply -f - <<'EOF'
apiVersion: v1
kind: Service
metadata:
  name: inventory-api
  namespace: brewbase
spec:
  selector:
    app.kubernetes.io/name: inventory-api
  ports:
  - port: 5000
    targetPort: 5000
    protocol: TCP
  type: ClusterIP
EOF

# valkey
kubectl -n brewbase apply -f - <<'EOF'
apiVersion: v1
kind: Service
metadata:
  name: valkey
  namespace: brewbase
spec:
  selector:
    app.kubernetes.io/name: valkey
  ports:
  - port: 6379
    targetPort: 6379
    protocol: TCP
  type: ClusterIP
EOF

# rabbitmq
kubectl -n brewbase apply -f - <<'EOF'
apiVersion: v1
kind: Service
metadata:
  name: rabbitmq
  namespace: brewbase
spec:
  selector:
    app.kubernetes.io/name: rabbitmq
  ports:
  - port: 5672
    targetPort: 5672
    protocol: TCP
  type: ClusterIP
EOF

say "=== Step 4: create headless Service for PostgreSQL ==="
kubectl apply -f "$WORK_DIR/postgres-headless.yaml"

say "=== Step 5: create LoadBalancer Service for web ==="
kubectl apply -f "$WORK_DIR/web-lb.yaml"

say "=== Step 6: wait for LoadBalancer external IP ==="
say "Make sure cloud-provider-kind is running in another terminal."
for i in $(seq 1 30); do
  LB_IP=$(kubectl get svc brewbase-web -n brewbase -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)
  if [ -n "$LB_IP" ]; then
    say "LoadBalancer IP: $LB_IP"
    break
  fi
  sleep 5
done

say ""
say "Solution applied. Run 'bash check.sh' to verify."
