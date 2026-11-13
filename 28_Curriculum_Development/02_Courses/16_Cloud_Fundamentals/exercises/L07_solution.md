# C16-L07 Troubleshooting: the VM that never came up: reference solution

The validator change below was run on 2026-11-13 on the author's machine (Windows Git Bash, CPython 3.13, PyYAML) against the fixed lab file with `permissions: "0644"` changed to `permissions: 0644`; the new check produced the FAIL line shown. The runbook commands for the cloud providers were not run (no cloud account) and carry the instruction to check current documentation.

## Part 1: sample runbook (`first-boot-runbook.md`, written for AWS; Azure and Google Cloud equivalents in brackets)

```markdown
# Runbook: Brewbase web VM is running but the site does not load
Commands are for AWS CLI v2; check current documentation before use.

## A. Unreachable (SSH and HTTP time out)
1. Platform view: `aws ec2 describe-instance-status --instance-ids ID` (status checks pass?) [provider API]
2. Console output: `aws ec2 get-console-output --instance-id ID --latest --output text` [provider console; Azure: az vm boot-diagnostics get-boot-log; GCP: gcloud compute instances get-serial-port-output]
3. Firewall: `aws ec2 describe-security-groups --group-ids SG` (80/443 from anywhere, 22 from admin IP) [provider API]
4. Route and address: instance has a public address; subnet route table has 0.0.0.0/0 to the internet gateway [provider API]
5. Outside test: `nc -vz IP 80` from another network; timeout = dropped, refused = host answered [your laptop]

## B. Reachable, no service (SSH works or connection refused on 80)
1. `cloud-init status --long` [on the VM]
2. `sudo grep -n "WARNING\|ERROR" /var/log/cloud-init.log | tail` [cloud-init log]
3. `sudo tail -60 /var/log/cloud-init-output.log` (apt and runcmd output) [output log]
4. `systemctl status nginx`, `journalctl -u nginx --no-pager | tail` [systemd]
5. `ss -ltn | grep :80` (0.0.0.0 or [::], not 127.0.0.1) [kernel sockets]
6. Host firewall: `sudo nft list ruleset`, `sudo ufw status` [on the VM]

## C. Service but wrong content
1. `curl -sI http://IP/` and `curl -s http://IP/ | head` from outside [outside test]
2. `sudo nginx -T | grep -n "server_name\|listen\|root"` (which server block answers) [nginx]
3. `ls -l /var/www/brewbase` and the write_files section of user-data [files and cloud-init]
4. Is the default site still enabled? `ls /etc/nginx/sites-enabled` [nginx]
5. Browser cache or CDN in front? Repeat with `curl` to the origin directly [outside test]
```

## Part 2: a fourth fault and its detector

Fault: in the file `/var/www/brewbase/index.html` entry, `permissions: "0644"` becomes `permissions: 0644`. YAML reads the unquoted value as the number 420, not the string cloud-init expects (cloud-init's schema check reports the wrong type; the exact message depends on the version). In validator terms:

```python
    for path, f in files.items():
        perm = f.get("permissions")
        if perm is not None and not isinstance(perm, str):
            bad(f"{path}: permissions {perm!r} was parsed as a number; quote it (for example \"0644\")")
```

Insert it before the check for the page file in `validate_userdata.py`. Recorded output on the faulty file:

```text
PASS first line is #cloud-config
PASS user-data parses as YAML
PASS user brewops authorises the key in id_lab.pub
PASS nginx listens on a non-loopback address (80 default_server)
FAIL /var/www/brewbase/index.html: permissions 420 was parsed as a number; quote it (for example "0644")
PASS Brewbase page is written to /var/www/brewbase/index.html
PASS nginx is in packages
```

Restoring the quotes makes every line PASS again.

## Part 3: second incident note

```markdown
# Incident note: index.html written with the wrong mode

## Symptom
After a template edit, the site files were missing or unreadable on some launches (hypothetical symptom; the exact effect depends on the cloud-init version) and the validator flagged the file.

## Cause
`permissions: 0644` was unquoted, so YAML parsed it as the number 420 instead of the string cloud-init expects. Depending on the version, cloud-init may reject the entry or interpret it wrongly; it does not always fail loudly, so `status: done` is not proof.

## Fix
Quoted the value (`permissions: "0644"`) and relaunched from the corrected file.

## Prevention
Run the validator and `cloud-init schema --config-file` in CI on every user-data change; add the type check for `permissions` to the validator; keep an external fetch test as a deployment gate.
```

## Marking notes

- Full marks need: a runbook with all three classes and evidence sources named; a fault that is not one of the lab's three; a detector or log excerpt; a note whose Prevention has mechanisms rather than intentions.
- Common weaknesses: steps that say "check the logs" without naming which log; faults that are cosmetic; prevention that says "be careful"; commands from one provider presented as universal.
