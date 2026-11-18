# L14 Practical Assignment — Hints

## Hint 1: nfpms block in .goreleaser.yaml
Add an `nfpms` section at the top level:
```yaml
nfpms:
  - package_name: webhook-service
    vendor: "Brewbase Team"
    homepage: "https://github.com/example/webhook-service"
    description: "Deploy-event webhook receiver"
    license: "MIT"
    formats:
      - rpm
    bindir: /usr/local/bin
    contents:
      - src: packaging/webhook-service.service
        dst: /etc/systemd/system/webhook-service.service
        type: config
```

## Hint 2: Builds filter
By default GoReleaser builds for all GOOS/GOARCH combinations in the `builds` block. The `nfpms` block produces packages only for `linux`. You may want to add `builds: [webhook-service]` to `nfpms` to reference the named build.

## Hint 3: Testing with Fedora
```bash
docker run --rm -v $(pwd)/dist:/dist fedora:40 \
  bash -c "rpm -i /dist/webhook-service_*.amd64.rpm && \
            ls /etc/systemd/system/webhook-service.service && \
            /usr/local/bin/webhook-service --version"
```

## Hint 4: systemd unit file
Create `packaging/webhook-service.service`:
```ini
[Unit]
Description=Brewbase Deploy Webhook Service
After=network.target

[Service]
ExecStart=/usr/local/bin/webhook-service --addr :8080
Restart=on-failure
User=nobody

[Install]
WantedBy=multi-user.target
```

## Hint 5: Snapshot check
Run `goreleaser check` to validate your `.goreleaser.yaml` before running the full snapshot.
