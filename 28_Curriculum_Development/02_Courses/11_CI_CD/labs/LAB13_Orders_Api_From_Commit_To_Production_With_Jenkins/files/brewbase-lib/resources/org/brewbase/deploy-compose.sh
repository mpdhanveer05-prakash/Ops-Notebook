#!/usr/bin/env bash
# Runs ON the target host: deploy-compose.sh <app> <image-by-digest> <host-port>
set -euo pipefail
APP="$1"; IMAGE="$2"; PORT="$3"
DIR="/opt/$APP"
mkdir -p "$DIR"
if [ -f "$DIR/current.txt" ]; then cp "$DIR/current.txt" "$DIR/previous.txt"; fi
cat > "$DIR/compose.yaml" <<YAML
name: $APP
services:
  $APP:
    image: $IMAGE
    restart: unless-stopped
    environment:
      PORT: "3000"
      IMAGE_REF: "$IMAGE"
    ports: ["$PORT:3000"]
YAML
docker compose -f "$DIR/compose.yaml" pull
docker compose -f "$DIR/compose.yaml" up -d --wait
echo "$IMAGE" > "$DIR/current.txt"
echo "deployed $IMAGE"
