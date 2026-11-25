---
id: C24-L20
title: "Patch management at scale"
course: C24
module: C24-M7
lesson_number: 20
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

Unpatched servers are the entry point for the majority of infrastructure compromises. At scale, applying patches without breaking services requires a structured approach: rings/waves to control rollout, automatic testing after each ring, and rollback capability for failed patches. This lesson builds a patching pipeline for the Brewbase estate covering both Linux (Ansible) and Windows (WSUS/Windows Update).

## 2. Prerequisites

- C24-L19: Fleet hardening with CIS benchmarks
- C24-L18: Disaster recovery engineering (snapshot before patching)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Design a ring-based patching strategy with automatic promotion gates
2. Apply patches to Linux servers with Ansible using `serial` for rolling updates
3. Configure WSUS or Windows Update for Business policies for Windows patching
4. Implement pre/post-patch validation checks (service health, disk space, kernel version)

## 4. Conceptual explanation

### Ring-based patching

A ring (or wave) strategy applies patches to progressively larger groups of servers in sequence, with a validation period between rings. If a patch breaks something in Ring 1, it is caught before it affects Ring 3 (production).

```
Ring 0: Canary (1-2 non-critical servers; patch immediately when available)
Ring 1: Dev/test (10% of fleet; patch 24 hours after Ring 0 passes)
Ring 2: Pre-production (20% of fleet; patch 1 week after Ring 1 passes)
Ring 3: Production (remaining 70%; patch 2 weeks after Ring 2 passes)
```

**Promotion gates:** Between rings, an automated check verifies:
- No new monitoring alerts generated
- Application smoke tests pass
- No unexpected service restarts logged

If a gate fails, the patch is held and the team investigates before promoting.

### Pre-patch checklist

Before patching any server:
1. **Snapshot/backup:** Take a VM snapshot or backup so the patch is reversible
2. **Disk space:** Ensure enough space for the package cache (>500 MB on Linux; >2 GB on Windows)
3. **Known issues:** Check the vendor's errata/known issues for the patches to be applied
4. **Maintenance window:** Confirm the server is in a maintenance window (monitoring silenced, dependent services notified)

### Linux patching with Ansible

```yaml
---
# patch-linux.yml — patching playbook with pre/post validation
- name: Patch Linux servers (ring-based)
  hosts: "{{ target_ring }}"   # pass -e target_ring=ring1 on command line
  serial: "{{ patch_serial | default('20%') }}"  # patch 20% at a time within the ring
  max_fail_percentage: 10      # abort if >10% of servers fail
  become: true

  pre_tasks:
    - name: Check disk space on /var and /boot
      shell: df -BG /var /boot | awk 'NR>1 {gsub("G","",$4); if ($4 < 1) exit 1}'
      register: disk_check
      failed_when: disk_check.rc != 0

    - name: Record kernel version before patching
      command: uname -r
      register: kernel_before

    - name: Check all monitored services are running before patching
      systemd:
        name: "{{ item }}"
        state: started
      check_mode: true
      loop: "{{ monitored_services | default([]) }}"
      register: service_check_before
      failed_when: service_check_before.failed

  tasks:
    - name: Update all packages (Rocky/RHEL)
      dnf:
        name: '*'
        state: latest
        update_cache: true
      when: ansible_os_family == "RedHat"

    - name: Update all packages (Ubuntu/Debian)
      apt:
        upgrade: dist
        update_cache: true
        cache_valid_time: 3600
      when: ansible_os_family == "Debian"

    - name: Check if reboot is required (Rocky/RHEL)
      command: needs-restarting -r
      register: reboot_required
      changed_when: reboot_required.rc == 1
      failed_when: false

    - name: Reboot if required
      reboot:
        reboot_timeout: 300
        post_reboot_delay: 30
        msg: "Rebooting for kernel/library updates"
      when: reboot_required.rc is defined and reboot_required.rc == 1

  post_tasks:
    - name: Record kernel version after patching
      command: uname -r
      register: kernel_after

    - name: Report kernel change
      debug:
        msg: "Kernel changed: {{ kernel_before.stdout }} → {{ kernel_after.stdout }}"
      when: kernel_before.stdout != kernel_after.stdout

    - name: Verify monitored services are running after reboot
      systemd:
        name: "{{ item }}"
        state: started
      loop: "{{ monitored_services | default([]) }}"

    - name: Run application smoke test
      uri:
        url: "http://{{ ansible_hostname }}/health"
        status_code: 200
        timeout: 30
      when: run_health_check | default(false) | bool
```

**Ansible inventory groups for rings:**
```ini
# inventory/hosts

[ring0]
brew-build01

[ring1]
brew-orders-dev01
brew-web-dev01

[ring2]
brew-orders-stg01
brew-web-stg01

[ring3]
brew-orders01
brew-orders02
brew-web01
brew-web02
```

**Running the playbook per ring:**
```bash
# Ring 1 (patch 2 servers at a time, serial=2)
ansible-playbook patch-linux.yml \
    -e target_ring=ring1 \
    -e "patch_serial=2" \
    -e "monitored_services=['orders-api', 'postgresql']" \
    -e run_health_check=true

# If Ring 1 passes, promote to Ring 2 after the gate period
```

### Windows patching

**Option 1: WSUS (Windows Server Update Services)**

WSUS is an on-premises Windows Update server that caches updates and provides granular approval and targeting.

```powershell
# Install WSUS role
Install-WindowsFeature UpdateServices -IncludeManagementTools

# Configure WSUS (run WSUS wizard or PowerShell)
Get-WsusServer | Set-WsusServerSynchronization -SyncFromMicrosoftUpdate
# Configure update categories and classifications, then synchronise

# Approve updates for a specific computer group (Ring 1)
$wsus = Get-WsusServer
$group = $wsus.GetComputerTargetGroups() | Where-Object {$_.Name -eq "Ring1"}
$updates = $wsus.GetUpdates() | Where-Object {-not $_.IsApproved -and $_.UpdateClassificationTitle -in @("Critical Updates","Security Updates")}
$updates | ForEach-Object {
    $_.Approve("Install", $group)
}

# Check compliance for Ring1 group
Get-WsusComputer -TargetGroupName "Ring1" |
    Get-WsusUpdate -Classification All -Approval AnyExceptDeclined -Status NeededOrNotApplicable |
    Group-Object UpdateClassificationTitle | Select-Object Name, Count
```

**Option 2: Windows Update for Business (WUfB)**

WUfB uses Group Policy or Intune to defer Windows Updates by a configurable number of days per ring. Simpler than WSUS; no on-premises infrastructure required; no approval step.

```powershell
# Group Policy keys for WUfB (or configure via GPO UI)
# Target: Computer Configuration → Administrative Templates → Windows Components → Windows Update

# Defer feature updates by 180 days (Ring 3)
Set-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" `
    -Name "DeferFeatureUpdatesPeriodInDays" -Value 180

# Defer quality (security) updates by 14 days (Ring 3), 7 days (Ring 2), 0 days (Ring 0)
Set-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" `
    -Name "DeferQualityUpdatesPeriodInDays" -Value 14

# Active hours (prevent reboots 08:00-22:00)
Set-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" `
    -Name "SetActiveHours" -Value 1
Set-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" `
    -Name "ActiveHoursStart" -Value 8
Set-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" `
    -Name "ActiveHoursEnd" -Value 22
```

**Hotpatching (Windows Server 2025 Datacenter Azure Edition):**

Hotpatching applies security patches without rebooting by patching in-memory code. Available for Windows Server 2025 Datacenter Azure Edition and Azure Stack HCI. Reduces reboots from monthly to quarterly.

```powershell
# Verify hotpatch eligibility
Get-WmiObject -Class Win32_OperatingSystem | Select-Object Caption, Version
# (Must be Windows Server 2025 Datacenter Azure Edition on Azure Arc or Azure VM)

# Check hotpatch status
Get-WUHistory | Where-Object {$_.Categories -like "*Hotpatch*"} | Select-Object -First 5
```

### Post-patch validation

```bash
#!/usr/bin/env bash
# post-patch-validation.sh — run after patching

set -euo pipefail

HOSTNAME=$(hostname)
FAILURES=0

check() {
    local name="$1" cmd="$2"
    if eval "$cmd" &>/dev/null; then
        echo "PASS: $name"
    else
        echo "FAIL: $name"
        ((FAILURES++))
    fi
}

check "Services running" "systemctl is-active --quiet orders-api postgresql nginx"
check "Health endpoint" "curl -sf http://localhost/health"
check "Disk space /var" "[ $(df -BG /var | awk 'NR==2{gsub(\"G\",\"\",$4);print $4}') -gt 2 ]"
check "No OOM events" "! journalctl --since '1 hour ago' | grep -q 'Out of memory'"
check "No failed systemd units" "! systemctl --failed | grep -v '0 loaded units listed'"

echo ""
echo "Post-patch validation: $FAILURES failures on $HOSTNAME"
exit $FAILURES
```

## 5. Architecture and working principles

```mermaid
graph TD
    ERRATA["Vendor errata\n(Rocky, Ubuntu, Microsoft)"]
    RING0["Ring 0: Canary\n(brew-build01)\nDay 0"]
    RING1["Ring 1: Dev/Test\n(10% fleet)\nDay 1"]
    RING2["Ring 2: Pre-prod\n(20% fleet)\nDay 7"]
    RING3["Ring 3: Production\n(70% fleet)\nDay 14"]
    GATE["Promotion gate\n(smoke tests\n+ monitoring)"]

    ERRATA --> RING0
    RING0 --> GATE
    GATE -->|pass| RING1
    RING1 --> GATE
    GATE -->|pass| RING2
    RING2 --> GATE
    GATE -->|pass| RING3
    GATE -->|fail| ERRATA

    style GATE fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**The Kernel 6.4 that broke NFS:** A major distribution update included a kernel with a regression in the NFS client. The team's Ring 0 server (a build server) uses no NFS. Ring 1 dev servers had NFS mounts but the mount was not in the post-patch validation script. The issue was discovered in Ring 2 when pre-production NFS mounts failed. Ring 3 (production) was not patched because Ring 2 failed its gate. Fix: add NFS mount checks to the post-patch validation script; Ring 1 should include at least one server of each service type.

**The Windows patch that rebooted at 09:30 AM:** A team deployed Windows Updates without active hours configured. The patches triggered an immediate reboot during business hours, taking down the ordering system for 15 minutes. Fix: configure active hours in Group Policy (08:00-22:00) and a maintenance window (02:00-06:00) for forced reboots.

**The WSUS that stopped syncing silently:** A team's WSUS server had a full disk on the update cache volume (500 GB). WSUS stopped downloading new updates but continued reporting to clients as healthy. Servers reported "Up to date" but were 4 months behind on patches. Fix: monitor WSUS disk usage and sync status; configure WSUS cleanup (declined updates, superseded updates) automatically.

## 7. Technical demonstration

```bash
# Check which packages need updates on Rocky Linux
dnf check-update --security 2>/dev/null | head -20

# List security-only updates
dnf updateinfo list security

# Apply only security updates (no feature updates)
ansible-playbook patch-linux.yml \
    -e target_ring=ring1 \
    -e "dnf_security_only=true"
# (Add `security: true` to dnf module in playbook for security-only updates)

# Check if reboot is needed
needs-restarting -r && echo "No reboot needed" || echo "Reboot required"

# List processes using deleted libraries (requires reboot or restart)
needs-restarting -s
```

## 8. Hands-on lab

**Lab C24-LAB20: Build the Brewbase patching pipeline**

Configure inventory groups for Ring 0, Ring 1, and Ring 3. Run the patch playbook against Ring 1 (two dev VMs) with `serial: 1`, pre/post validation, and health checks. After Ring 1 completes, run the post-patch validation script on both servers. Demonstrate that if the health check fails on a server, Ansible stops and does not proceed to the next host.

**Success criteria:**
- Ring 1 playbook runs with `serial: 1` (patches one host, validates, then moves to the second)
- `ansible-playbook` output shows `pre_tasks` and `post_tasks` for each host
- `max_fail_percentage: 10` triggers abort if the first host's post-patch validation fails
- `dnf check-update` on Ring 1 servers returns no pending updates after the playbook

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Patching all servers simultaneously | A bad patch breaks the entire fleet simultaneously | Always use rings/serial; never patch all servers in one Ansible run |
| No reboot detection | Kernel/library updates take effect only after reboot; services use old libraries; vulnerabilities not fully remediated | Use `needs-restarting -r` (Linux) or `Test-PendingReboot` (Windows) and schedule reboots |
| WSUS disk full | WSUS stops syncing; servers stop receiving updates; team believes servers are up to date | Monitor WSUS disk space; run WSUS Server Cleanup Wizard monthly |
| Post-patch validation checks only the patched service | Patch dependency breaks an unrelated service | Validate ALL monitored services after patching, not just the directly relevant service |

## 10. Best practices

1. **Never patch more than 20% of a production tier simultaneously** — if the patch causes a problem, 80% of the tier is still serving traffic while you investigate.
2. **Always take a snapshot before patching** — a VM snapshot enables instant rollback if post-patch validation fails; delete the snapshot after the validation period (> 7 days) to reclaim disk space.
3. **Apply security-only updates more aggressively than feature updates** — security patches for CVEs with CVSS ≥ 9 (critical) should bypass the ring delay; feature updates follow the full ring schedule.
4. **Report patch compliance as a metric** — track "% of servers patched within 30 days of release" as a KPI; alert if any server is > 90 days behind on critical patches.
5. **Keep the patch window short** — a maintenance window that runs patches + reboots + validation in < 2 hours reduces change risk; long windows accumulate multiple patches in a single change, making root cause analysis of failures harder.

## 11. Knowledge check

1. The purpose of `serial: "20%"` in an Ansible playbook for patching is:
   a) To limit CPU usage during the patch run to 20%
   b) To instruct Ansible to patch only 20% of the target hosts at a time (in batches), completing the full task sequence (pre_tasks, tasks, post_tasks) for each batch before moving to the next; this implements rolling updates at the playbook level — if post-patch validation fails for a host in the first batch, Ansible stops (combined with `max_fail_percentage`) before patching the remaining 80% of the fleet
   c) To schedule the patching job to run for 20% of the maintenance window
   d) To skip 20% of the servers randomly

2. WSUS differs from Windows Update for Business (WUfB) in that:
   a) WSUS supports Linux patching; WUfB is Windows only
   b) WSUS is an on-premises server that downloads, caches, and approves updates centrally before distributing them to clients — it provides approval control (you decide which updates go to which servers, with a testing period) and does not require internet access from the managed servers; WUfB uses Group Policy deferral periods to delay updates by a fixed number of days per ring without an approval step, requires clients to reach Microsoft's Windows Update servers (internet access), and has less fine-grained control but is simpler to operate
   c) WUfB is for enterprise; WSUS is for home use
   d) WSUS is free; WUfB requires a Microsoft 365 licence

3. `needs-restarting -r` on Rocky Linux exits non-zero (exit code 1) when:
   a) The system has not been restarted for more than 30 days
   b) Core system libraries or the kernel have been updated and require a reboot for the changes to take full effect; this is determined by comparing the running kernel version against the installed kernel package, and by checking if any running processes are using old versions of shared libraries (detected via `/proc/<pid>/maps`); a patched vulnerability in a library is not fully remediated until all processes using that library have been restarted (via reboot or selective service restart)
   c) There are pending package updates not yet applied
   d) The SSH service needs to be restarted

4. Hotpatching on Windows Server 2025 Datacenter Azure Edition works by:
   a) Applying patches without testing on a canary server first
   b) Patching the in-memory code of running processes without requiring a reboot; the patch is applied to the loaded DLL/kernel in memory, so the fix takes effect immediately without restarting the system; this reduces required reboots from monthly (every Patch Tuesday) to approximately quarterly (the patches that require a reboot are released less frequently); it is available only on specific Azure-integrated Windows Server editions, not on generic Windows Server installations
   c) Downloading patches from Windows Update without user approval
   d) Using live kernel patching the same way as kpatch or ksplice on Linux

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Extend the Ansible patching playbook to support a `dnf_security_only` variable: when set to `true`, only apply security updates (`dnf update --security`); when `false`, apply all updates. Add a task that records which packages were updated (compare the installed package list before and after) and stores the diff in `/var/log/patch-$(date +%Y%m%d).log`.
2. Research Canonical Livepatch (Ubuntu) and kpatch (RHEL/Rocky) as alternatives to full kernel reboots. How do they work (which kernel changes can be patched live vs require a reboot)? What are the licensing costs? Should Brewbase's production orders servers (Rocky Linux) use kpatch to reduce reboot frequency? Write a recommendation.
3. Build a patch compliance Prometheus exporter in Python or Bash that exposes two metrics: `security_patches_pending_count{hostname=...}` (number of pending security patches) and `days_since_last_patch{hostname=...}` (days since the last successful patch). Deploy it as a systemd service and configure a Prometheus alert that fires when `security_patches_pending_count > 0` for more than 7 days.

## 13. Lesson summary

Ring-based patching applies updates to progressively larger server groups with promotion gates between rings, limiting blast radius when a patch causes problems. Ansible's `serial` parameter implements rolling updates within a ring; `max_fail_percentage` aborts if too many servers fail post-patch validation. Pre-patch checks (disk space, service health, snapshot) and post-patch validation (service restart, health endpoint, smoke tests) are essential for safe automated patching. WSUS provides on-premises update approval and caching; WUfB uses deferral periods for simpler cloud-managed patching. `needs-restarting -r` determines whether a reboot is required after library or kernel updates.

## 14. Further learning

- [Ansible dnf module documentation](https://docs.ansible.com/ansible/latest/collections/ansible/builtin/dnf_module.html)
- [Windows Update for Business documentation](https://learn.microsoft.com/en-us/windows/deployment/update/waas-manage-updates-wufb)
- [WSUS documentation](https://learn.microsoft.com/en-us/windows-server/administration/windows-server-update-services/get-started/windows-server-update-services-wsus)
- [kpatch live kernel patching](https://github.com/dynup/kpatch)
