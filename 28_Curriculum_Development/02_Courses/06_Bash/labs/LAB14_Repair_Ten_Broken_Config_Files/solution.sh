#!/usr/bin/env bash
# C06-LAB14 reference solution: write the repaired versions of the ten files into ~/c06-lab14/configs.
# Each fix is the smallest change that makes the file load with the intended values.
set -euo pipefail
cd "$HOME/c06-lab14/configs"

# 01: a TAB indented the list item; YAML allows only spaces for indentation.
cat > 01-compose.yaml <<'EOF'
services:
  orders:
    image: brewbase/orders-api:1.4.2
    ports:
      - "8080:8080"
    environment:
      LOG_LEVEL: info
EOF

# 02: YAML 1.1 loaders read the key on as the boolean true; quote it.
cat > 02-ci.yml <<'EOF'
name: test
"on":
  push:
    branches: [main]
jobs:
  test:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@v4
      - run: make test
EOF

# 03: shell was indented 3 spaces instead of 4, so it was not part of the list item's mapping.
cat > 03-cloud-init.yaml <<'EOF'
#cloud-config
hostname: ubu-web1
users:
  - name: deploy
    groups: [sudo]
    shell: /bin/bash
package_update: true
EOF

# 04: image of the second container was indented deeper than name.
cat > 04-deployment.yaml <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: orders-api
spec:
  replicas: 3
  template:
    spec:
      containers:
      - name: orders-api
        image: brewbase/orders-api:1.4.2
      - name: log-shipper
        image: brewbase/shipper:2.0
EOF

# 05: JSON forbids a trailing comma.
cat > 05-package.json <<'EOF'
{
  "name": "brewbase-web",
  "version": "1.4.2",
  "private": true,
  "scripts": {
    "test": "vitest run",
    "build": "vite build"
  }
}
EOF

# 06: JSON has no comments and only double-quoted strings.
cat > 06-settings.json <<'EOF'
{
  "seasonal_menu": true,
  "max_items": 40
}
EOF

# 07: NO is a YAML 1.1 boolean (false); quote country codes.
cat > 07-stores.yaml <<'EOF'
stores:
  - city: Oslo
    country: "NO"
    open: "07:00"
  - city: Lisbon
    country: "PT"
    open: "07:30"
EOF

# 08: 3.10 and 1.10 are floats (3.1 and 1.1); version strings must be quoted.
cat > 08-versions.yaml <<'EOF'
runtime:
  python: "3.10"
  node: 22
  api_version: "1.10"
EOF

# 09: a plain multi-line scalar is folded into one line; a literal block keeps the newlines.
cat > 09-motd.yaml <<'EOF'
motd: |
  Welcome to Brewbase.
  Maintenance every Sunday 02:00-03:00 UTC.
  Contact ops@example.com.
EOF

# 10: a missing comma between array elements, and an unquoted key.
cat > 10-menu.json <<'EOF'
{
  "items": [
    {"id": 1, "name": "Espresso", "price_cents": 250},
    {"id": 2, "name": "Flat white", "price_cents": 340}
  ],
  "currency": "EUR"
}
EOF
echo "wrote ten repaired files in $PWD"
