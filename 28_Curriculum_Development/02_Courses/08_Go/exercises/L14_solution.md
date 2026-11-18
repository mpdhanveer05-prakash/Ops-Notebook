# L14 Practical Assignment — Reference Solution

## .goreleaser.yaml nfpms addition

```yaml
nfpms:
  - id: webhook-service-rpm
    package_name: webhook-service
    vendor: "Brewbase Team"
    homepage: "https://github.com/example/webhook-service"
    description: "Brewbase deploy-event webhook receiver with Prometheus metrics"
    license: "MIT"
    formats:
      - rpm
    builds:
      - webhook-service
    bindir: /usr/local/bin
    contents:
      - src: packaging/webhook-service.service
        dst: /etc/systemd/system/webhook-service.service
        type: config
        file_info:
          mode: 0644
```

## packaging/webhook-service.service

```ini
[Unit]
Description=Brewbase Deploy Webhook Service
Documentation=https://github.com/example/webhook-service
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=nobody
Group=nobody
ExecStart=/usr/local/bin/webhook-service --addr :8080
Restart=on-failure
RestartSec=5s
LimitNOFILE=65536

[Install]
WantedBy=multi-user.target
```

## Verification script

```bash
#!/bin/bash
set -e

# Build snapshot
goreleaser release --snapshot --clean

# Find the RPM
RPM=$(ls dist/*.rpm | head -1)
echo "Testing RPM: $RPM"

# Install and verify in a Fedora container
docker run --rm \
  -v "$(pwd)/dist:/dist:ro" \
  fedora:40 bash -c "
    rpm -i /dist/$(basename $RPM) &&
    test -f /etc/systemd/system/webhook-service.service &&
    /usr/local/bin/webhook-service --version
  "

echo "RPM test passed"

# Verify checksums
cd dist && sha256sum --check checksums.txt
echo "Checksums verified"
```

**Key points:**
- `type: config` marks the service file as a configuration file so RPM preserves local edits on upgrade.
- `builds: [webhook-service]` ties the package to the named build to avoid inadvertent cross-platform packages.
- The `nfpms` block is additive — the existing archives and docker sections are unchanged.
