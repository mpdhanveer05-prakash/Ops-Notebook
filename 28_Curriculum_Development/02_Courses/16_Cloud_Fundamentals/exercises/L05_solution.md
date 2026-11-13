# C16-L05 Cloud virtual machines and cloud-init bootstrapping: reference solution

The YAML below was parsed with Python and PyYAML on the author's machine (Windows Git Bash, CPython 3.13) and the checks in the acceptance criteria were evaluated by script. It was not booted on a VM and not passed to `cloud-init schema`, so run `cloud-init schema --config-file worker-user-data.yaml` on an Ubuntu 24.04 VM before relying on it.

## Part 1: `worker-user-data.yaml`

```yaml
#cloud-config
users:
  - name: brewops
    groups: [sudo]
    shell: /bin/bash
    sudo: "ALL=(ALL) NOPASSWD:ALL"
    lock_passwd: true
    ssh_authorized_keys:
      - ssh-ed25519 AAAAC3...your-public-key... brewops-lab
package_update: true
packages:
  - python3
  - python3-venv
write_files:
  - path: /opt/brewbase/worker.py
    permissions: "0644"
    content: |
      import time
      print("worker started", flush=True)
      while True:
          time.sleep(30)
  - path: /etc/systemd/system/brewbase-worker.service
    permissions: "0644"
    content: |
      [Unit]
      Description=Brewbase worker (placeholder)
      After=network.target

      [Service]
      User=brewops
      ExecStart=/usr/bin/python3 /opt/brewbase/worker.py
      Restart=on-failure

      [Install]
      WantedBy=multi-user.target
runcmd:
  - [ufw, allow, "22/tcp"]
  - [ufw, --force, enable]
  - [systemctl, daemon-reload]
  - [systemctl, enable, --now, brewbase-worker]
```

Notes for marking: the worker needs no inbound port at all except SSH; a stricter answer drops `22/tcp` and uses an agent-based session tool. The public key is a placeholder; a real file contains the learner's own public key. Writing the unit file with `write_files` runs before the `brewops` user is fully set up on some versions of cloud-init; this is harmless because the unit only names the user and is started in `runcmd`, which runs last.

## Part 2: `worker-sizing.md`

```markdown
# Worker sizing

Profile: 5 orders per second at peak, 10 ms of CPU per order, 80 MB of memory (assumptions given in the assignment).
CPU: 5 x 10 ms = 50 ms of CPU per second = 0.05 vCPU. Memory: 80 MB plus about 400 MB for the OS = under 0.6 GB.
Family: general purpose or burstable, smallest size with 1 GB of memory or more. A burstable size is suitable
because the average (5 percent of one vCPU) is below a typical 20 percent baseline, so credits accumulate.
Risk: if orders grow 4x or the worker starts doing heavy work, recheck; the credit balance metric tells us.
Architecture: Arm is possible because the worker is plain Python, but only after `uname -m` and dependency checks.

## Billing by state (check the provider pricing page; hedge wording)
| State | Compute | Disk | Public address |
|---|---|---|---|
| Running | billed | billed | billed if one is attached (public IPv4 is charged on AWS; check others) |
| Stopped | not billed (Azure: only if deallocated) | billed | billed if reserved or, on AWS, whenever it exists |
| Deleted | not billed | boot disk deleted by default; data disks and snapshots may remain | stops after the address is released |
```

## Marking against the acceptance criteria

| Criterion | Evidence |
|---|---|
| Valid YAML, first line `#cloud-config` | `python -c "import yaml;yaml.safe_load(open('worker-user-data.yaml'))"` succeeds; `head -1` shows `#cloud-config` |
| User, key, packages, two files, runcmd enables the unit | all present above |
| No secrets | only a public key placeholder |
| Arithmetic | 5 x 10 ms = 50 ms = 0.05 vCPU shown |
| Billing table | compute, disk and address distinguished for three states |

Common weak answers: choosing an expensive family without arithmetic; saying a stopped VM "costs nothing"; opening ports the worker does not use; unquoted `permissions`.
