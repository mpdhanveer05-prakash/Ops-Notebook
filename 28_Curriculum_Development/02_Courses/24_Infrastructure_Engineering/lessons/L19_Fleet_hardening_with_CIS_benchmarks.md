---
id: C24-L19
title: "Fleet hardening with CIS benchmarks"
course: C24
module: C24-M7
lesson_number: 19
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

A new OS installation has hundreds of default settings that favour compatibility and ease of use over security. CIS Benchmarks provide vendor-neutral, consensus-based security configuration recommendations for every major OS, database, and application. This lesson applies CIS Benchmarks to the Brewbase fleet using OpenSCAP (Linux) and Microsoft Security Baselines (Windows), measures compliance, and remediates failures with Ansible.

## 2. Prerequisites

- C24-L11: Enterprise DNS and DHCP, and Linux in the domain
- C03-L08: Windows Server security fundamentals

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Scan a Linux server for CIS Benchmark compliance using OpenSCAP
2. Apply Microsoft Security Baselines to Windows servers using Group Policy or DSC
3. Write an Ansible playbook to remediate common CIS findings across the Linux fleet
4. Distinguish between Level 1 (minimum security) and Level 2 (defense-in-depth) CIS controls

## 4. Conceptual explanation

### CIS Benchmarks

The Center for Internet Security (CIS) publishes free hardening guides for every major platform. Each benchmark contains numbered controls grouped by category (access control, logging, filesystem, network, etc.). Each control has:
- A title and description
- An audit procedure (how to check the current state)
- A remediation procedure (how to fix it)
- A rationale (why this matters)
- A CVSS or risk rating

**CIS Levels:**
- **Level 1:** Minimum security baseline; minimal operational impact; suitable for all systems
- **Level 2:** Defense-in-depth; may impact functionality; suitable for high-value or high-exposure systems

For Brewbase: Level 1 for all servers; Level 2 for external-facing servers (brew-proxy01, brew-web01/02) and servers handling payment data.

### Key CIS controls for Rocky Linux 9

| Control | Category | Remediation |
|---|---|---|
| 1.1.1 Disable unused filesystems (cramfs, freevxfs, jffs2) | Filesystem | Blacklist modules in /etc/modprobe.d/ |
| 1.6.1 Core dumps restricted | Kernel | `fs.suid_dumpable = 0` in sysctl |
| 2.1 Disable unused services (Avahi, cups, nfs-server if not needed) | Services | `systemctl disable --now` |
| 3.2 IPv6 disabled if not used | Network | `net.ipv6.conf.all.disable_ipv6 = 1` |
| 3.3 Firewall rules (nftables/firewalld) | Network | Configure default-deny with explicit allow rules |
| 4.2 Journald centrally forwarded | Logging | Configure rsyslog/journald forwarding |
| 5.1 cron access restricted | Cron | /etc/cron.allow exists; /etc/cron.deny removed |
| 5.2 SSH hardening | SSH | Disable root login, protocol v1, empty passwords; set MaxAuthTries 4 |
| 5.3 PAM strong passwords | Authentication | pwquality: minlen=14, dcredit=-1, ucredit=-1 |
| 5.4 Shadow password settings | Authentication | PASS_MAX_DAYS 365, PASS_MIN_DAYS 1, PASS_WARN_AGE 7 |
| 6.1 Audit daemon enabled | Auditd | Enable and configure auditd |
| 6.2 Filesystem permissions | Filesystem | /etc/passwd, /etc/shadow permissions |

### OpenSCAP: automated compliance scanning

OpenSCAP is a NIST-validated implementation of the SCAP (Security Content Automation Protocol) standard. It reads XCCDF (eXtensible Configuration Checklist Description Format) profiles and checks each control against the system.

```bash
# Install OpenSCAP on Rocky Linux 9
dnf install openscap openscap-scanner scap-security-guide

# List available profiles for Rocky Linux
oscap info /usr/share/xml/scap/ssg/content/ssg-rl9-ds.xml | grep -E "Profile:|Title:"
# Profile: xccdf_org.ssgproject.content_profile_cis_workstation_l1
# Profile: xccdf_org.ssgproject.content_profile_cis_workstation_l2
# Profile: xccdf_org.ssgproject.content_profile_cis_server_l1
# Profile: xccdf_org.ssgproject.content_profile_cis_server_l2

# Run a CIS Level 1 Server scan and generate an HTML report
oscap xccdf eval \
    --profile xccdf_org.ssgproject.content_profile_cis_server_l1 \
    --results /tmp/cis-scan-results.xml \
    --report /tmp/cis-scan-report.html \
    /usr/share/xml/scap/ssg/content/ssg-rl9-ds.xml

# View summary
grep -E "fail|pass|notchecked" /tmp/cis-scan-results.xml | \
    awk -F'"' '{print $2}' | sort | uniq -c | sort -rn | head -5

# Generate an Ansible remediation playbook from the scan results
oscap xccdf generate fix \
    --profile xccdf_org.ssgproject.content_profile_cis_server_l1 \
    --fix-type ansible \
    --result-id "" \
    --output /tmp/cis-remediation-playbook.yml \
    /tmp/cis-scan-results.xml
```

**Interpreting results:**
- `pass`: control is satisfied
- `fail`: control is not satisfied (a finding to remediate)
- `notchecked`: control could not be automatically evaluated (requires manual review)
- `notapplicable`: control does not apply to this system configuration

### Key CIS SSH hardening controls

```bash
# /etc/ssh/sshd_config — CIS-compliant settings

PermitRootLogin no              # CIS 5.2.10
MaxAuthTries 4                  # CIS 5.2.7
PermitEmptyPasswords no         # CIS 5.2.11
PasswordAuthentication yes      # (use keys where possible; no = key-only)
PubkeyAuthentication yes

IgnoreRhosts yes                # CIS 5.2.6
HostbasedAuthentication no      # CIS 5.2.6

X11Forwarding no                # CIS 5.2.4 (unless needed)
AllowAgentForwarding no         # CIS 5.2.12

Ciphers aes256-ctr,aes192-ctr,aes128-ctr          # CIS 5.2.14
MACs hmac-sha2-512,hmac-sha2-256                   # CIS 5.2.15
KexAlgorithms curve25519-sha256,diffie-hellman-group-exchange-sha256  # CIS 5.2.16

ClientAliveInterval 300         # CIS 5.2.19
ClientAliveCountMax 3
LoginGraceTime 60               # CIS 5.2.20
MaxSessions 10                  # CIS 5.2.22

Banner /etc/issue.net           # CIS 5.2.23
```

### Microsoft Security Baselines

Microsoft publishes Security Compliance Toolkit (SCT) containing Group Policy Objects (GPOs) and DSC configurations aligned with CIS and DISA STIG benchmarks.

```powershell
# Download Security Compliance Toolkit from Microsoft
# (manual download; link: https://www.microsoft.com/en-us/download/details.aspx?id=55319)

# Import baseline GPO into AD
Import-GPO -BackupGpoName "MSFT Windows Server 2025 - Domain Controller" `
    -Path "C:\SCT\Windows Server 2025\GPOs" `
    -TargetName "Brewbase-DC-Baseline" `
    -MigrationTable "C:\SCT\Windows Server 2025\GPOs\migration.migtable"

# Link GPO to Domain Controllers OU
New-GPLink -Name "Brewbase-DC-Baseline" `
    -Target "OU=Domain Controllers,DC=brewbase,DC=local" `
    -Order 1

# Generate a compliance report with LGPO tool
LGPO.exe /parse /q /m "C:\SCT\Windows Server 2025\GPOs" > C:\Reports\lgpo-report.txt

# Check effective settings on a machine (rsop)
Get-GPResultantSetOfPolicy -ReportType HTML -Path C:\Reports\rsop-$(hostname).html
```

**Key Windows CIS controls:**
- Account lockout (3 attempts, 30-minute lockout duration)
- Password policy (14+ chars, complexity enabled, 90-day max age)
- Audit policy (logon/logoff, account management, process creation)
- Windows Firewall enabled with default-deny inbound
- SMBv1 disabled
- PowerShell Script Block Logging enabled
- WDigest authentication disabled (prevents credential theft)
- Local Administrator account renamed and disabled

```powershell
# Key hardening commands
# Disable SMBv1
Set-SmbServerConfiguration -EnableSMB1Protocol $false -Force

# Enable PowerShell Script Block Logging
$sbLogPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging"
if (-not (Test-Path $sbLogPath)) { New-Item -Force $sbLogPath }
Set-ItemProperty $sbLogPath -Name "EnableScriptBlockLogging" -Value 1

# Disable WDigest
Set-ItemProperty -Path "HKLM:\System\CurrentControlSet\Control\SecurityProviders\WDigest" `
    -Name "UseLogonCredential" -Value 0

# Account lockout policy
net accounts /lockoutthreshold:3 /lockoutwindow:30 /lockoutduration:30
```

### Ansible CIS remediation playbook

```yaml
---
# cis-linux-l1.yml — Partial CIS Level 1 remediation for Rocky Linux 9
- name: CIS Level 1 — Brewbase Linux fleet
  hosts: linux_servers
  become: true
  tasks:

    - name: "CIS 1.1.1 — Blacklist unused filesystems"
      blockinfile:
        path: /etc/modprobe.d/cis-unused-fs.conf
        create: true
        block: |
          install cramfs /bin/false
          install freevxfs /bin/false
          install jffs2 /bin/false
          install hfs /bin/false
          install hfsplus /bin/false
          install squashfs /bin/false
          install udf /bin/false

    - name: "CIS 1.6.1 — Restrict core dumps"
      sysctl:
        name: fs.suid_dumpable
        value: "0"
        sysctl_file: /etc/sysctl.d/99-cis.conf
        reload: true

    - name: "CIS 3.1 — Disable IPv6 if not in use"
      sysctl:
        name: "{{ item }}"
        value: "1"
        sysctl_file: /etc/sysctl.d/99-cis.conf
        reload: true
      loop:
        - net.ipv6.conf.all.disable_ipv6
        - net.ipv6.conf.default.disable_ipv6
      when: not brewbase_ipv6_enabled | default(false)

    - name: "CIS 5.2 — SSH hardening"
      lineinfile:
        path: /etc/ssh/sshd_config
        regexp: "{{ item.regexp }}"
        line: "{{ item.line }}"
        state: present
      loop:
        - { regexp: '^#?PermitRootLogin', line: 'PermitRootLogin no' }
        - { regexp: '^#?MaxAuthTries', line: 'MaxAuthTries 4' }
        - { regexp: '^#?PermitEmptyPasswords', line: 'PermitEmptyPasswords no' }
        - { regexp: '^#?X11Forwarding', line: 'X11Forwarding no' }
        - { regexp: '^#?ClientAliveInterval', line: 'ClientAliveInterval 300' }
        - { regexp: '^#?ClientAliveCountMax', line: 'ClientAliveCountMax 3' }
        - { regexp: '^#?LoginGraceTime', line: 'LoginGraceTime 60' }
      notify: Restart sshd

    - name: "CIS 5.3 — PAM password quality"
      lineinfile:
        path: /etc/security/pwquality.conf
        regexp: "{{ item.regexp }}"
        line: "{{ item.line }}"
      loop:
        - { regexp: '^#?\s*minlen', line: 'minlen = 14' }
        - { regexp: '^#?\s*dcredit', line: 'dcredit = -1' }
        - { regexp: '^#?\s*ucredit', line: 'ucredit = -1' }
        - { regexp: '^#?\s*lcredit', line: 'lcredit = -1' }
        - { regexp: '^#?\s*ocredit', line: 'ocredit = -1' }

    - name: "CIS 6.1 — Ensure auditd is running"
      service:
        name: auditd
        state: started
        enabled: true

  handlers:
    - name: Restart sshd
      service:
        name: sshd
        state: restarted
```

## 5. Architecture and working principles

```mermaid
graph TD
    SCAP["OpenSCAP scan\n(nightly, all Linux servers)\nReport → /reports/cis/"]
    BASELINE["Microsoft SCT GPOs\n(Group Policy → DCs and servers)"]
    ANSIBLE["Ansible CIS playbook\ncis-linux-l1.yml\n(weekly remediation run)"]
    DRIFT["Drift detection\nCompare scan results\nweek-over-week"]

    SCAP --> DRIFT
    DRIFT -->|"new failures"| ANSIBLE
    BASELINE --> DRIFT

    style SCAP fill:#34a853,color:#fff
    style ANSIBLE fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**The root SSH login that wasn't closed:** A team applied CIS hardening but missed `PermitRootLogin no` on two build servers because those servers were exempted from the Ansible run ("they're temporary"). Six months later, a port scan by an external pentester found those servers with root SSH accessible on port 22 with a known weak password. The exemption list had grown to 11 servers. Fix: no exemptions without an expiry date; re-scan weekly with OpenSCAP; fail the CI pipeline if critical findings increase week-over-week.

**The SMBv1 disabled in production without testing:** A team applied the CIS Windows baseline from a GPO without testing. SMBv1 disable (`Set-SmbServerConfiguration -EnableSMB1Protocol $false`) broke two 2008-era devices that still used SMBv1 for file sharing. The devices could no longer reach the file server. Fix: before applying SMBv1 disable in production, audit all SMB1 clients (`Get-SmbSession -Dialect 1 | Select-Object ClientComputerName`) and upgrade or retire them first.

**The CIS Level 2 control that broke the application:** A developer applied CIS Level 2 on an application server which included disabling core dumps. The application development team relied on core dumps for debugging crashes. The control was correct for a production server but broke the team's workflow. Fix: apply Level 2 only to production and external-facing servers; application development and test servers may warrant Level 1 only; document all exceptions with business justification.

## 7. Technical demonstration

```bash
# Run OpenSCAP scan and show pass/fail summary
oscap xccdf eval \
    --profile xccdf_org.ssgproject.content_profile_cis_server_l1 \
    --results /tmp/cis-results.xml \
    /usr/share/xml/scap/ssg/content/ssg-rl9-ds.xml 2>/dev/null

# Count passes and failures
echo "--- CIS Level 1 Server Scan Summary ---"
grep -c 'result>pass' /tmp/cis-results.xml   | xargs -I{} echo "Pass: {}"
grep -c 'result>fail' /tmp/cis-results.xml   | xargs -I{} echo "Fail: {}"

# List first 10 failures
grep -A5 'result>fail' /tmp/cis-results.xml | grep 'idref' | head -10
```

## 8. Hands-on lab

**Lab C24-LAB19: Scan and harden brew-orders01**

Run an OpenSCAP CIS Level 1 scan on `brew-orders01`, record the initial pass/fail count, apply the Ansible CIS playbook, re-scan, and compare results. Document 5 specific findings: what failed, what the CIS control says, what the Ansible task changed, and the result of the second scan.

**Success criteria:**
- Initial scan documented (pass/fail count and HTML report saved)
- Ansible playbook runs without errors
- Second scan shows ≥ 15% improvement in pass count
- 5 specific findings documented with before/after evidence

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Applying CIS without testing in a lab first | CIS controls can break applications (SMBv1, core dumps, SSH ciphers) | Always test in a non-production environment; run application smoke tests after each control |
| Using oscap-generated remediation playbook without review | Auto-generated playbooks may apply incorrect values or miss context | Review every task in the auto-generated playbook before running; it is a starting point, not production-ready |
| Not tracking exceptions | "Temporary" exceptions become permanent; compliance posture erodes | Track exceptions in a register with justification and expiry date; re-audit quarterly |
| Applying Level 2 to all servers | Level 2 controls may break functionality for non-critical systems | Level 2 for external-facing and high-value servers only; Level 1 for all others |

## 10. Best practices

1. **Scan before hardening to establish a baseline** — a before/after comparison proves the hardening worked and is required for compliance audits.
2. **Store scan reports in version control** — weekly scans stored in git enable trend analysis (is compliance improving or degrading?).
3. **Automate remediation but require human review for new controls** — an auto-remediation loop catches drift reliably, but new controls should be tested in a lab before being added to the loop.
4. **Align CIS controls with your compliance framework** — CIS Benchmark Level 1 maps closely to PCI-DSS SAQ A and ISO 27001 Annex A; use this mapping to satisfy auditors without custom checklists.
5. **Keep the Ansible CIS playbook idempotent** — running it multiple times must produce the same result without errors; use `lineinfile` with `regexp` for file edits, never `shell` with `echo >>`.

## 11. Knowledge check

1. CIS Benchmark Level 1 versus Level 2 differs in that:
   a) Level 1 covers only network controls; Level 2 covers all controls
   b) Level 1 controls are the minimum security baseline with minimal operational impact, appropriate for all systems; Level 2 adds defense-in-depth controls that may affect functionality (disabling features, restricting services further, more aggressive audit logging) and is recommended only for high-value or high-exposure systems; applying Level 2 to all systems risks breaking functionality without proportionate security benefit
   c) Level 2 is for Windows only; Level 1 for Linux only
   d) Level 2 requires a CIS subscription; Level 1 is free

2. OpenSCAP's `oscap xccdf eval` command checks compliance by:
   a) Attempting to exploit the system using known CVEs
   b) Reading an XCCDF profile (a machine-readable checklist distributed as the SCAP Security Guide), running each check against the live system state (examining file contents, kernel parameters, running services, user account settings, and package lists), and recording a pass/fail result for each control; the results are written to an XML file and an optional HTML report for human review; it does not modify the system
   c) Comparing the system's package versions against a known-good image
   d) Running a network port scan to identify open services

3. Disabling SMBv1 is a critical CIS control because:
   a) SMBv1 is slower than SMBv2 and SMBv3
   b) SMBv1 has multiple severe vulnerabilities (EternalBlue, MS17-010, used by WannaCry and NotPetya ransomware to spread laterally across Windows networks); it has been deprecated since 2014 and is disabled by default in modern Windows versions; it should never be used in a production environment; before disabling it, audit all SMB1 clients to avoid breaking legacy devices
   c) SMBv1 does not support encryption
   d) SMBv1 requires a Windows Server licence fee

4. The `sysctl` Ansible module with `sysctl_file: /etc/sysctl.d/99-cis.conf` is preferable to editing `/etc/sysctl.conf` directly because:
   a) The sysctl module is faster than editing files
   b) Writing CIS sysctl settings to a dedicated file in `/etc/sysctl.d/` (such as `99-cis.conf`) keeps hardening changes separate from OS defaults and other application configuration; it also makes it easy to identify which settings come from CIS hardening versus other configuration management; the high numeric prefix (99) ensures CIS settings are loaded last and override earlier files; this makes the configuration auditable and reversible (remove the file to undo all CIS sysctl changes)
   c) `/etc/sysctl.conf` is not read on Rocky Linux 9
   d) The sysctl module requires a dedicated file to function

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Extend the Ansible CIS playbook to cover the following additional controls: auditd rules for file access on `/etc/passwd`, `/etc/shadow`, and `/etc/sudoers` (CIS 6.2); `cron.allow` and `cron.deny` configuration (CIS 5.1); and `PASS_MAX_DAYS`, `PASS_MIN_DAYS`, and `PASS_WARN_AGE` in `/etc/login.defs` (CIS 5.4). Make all tasks idempotent and tagged with the CIS control number for selective execution.
2. Research the DISA STIG (Security Technical Implementation Guide) for RHEL/Rocky Linux. How does it differ from the CIS Benchmark? Which is more prescriptive? What tools does DISA provide for auditing STIG compliance? Under what circumstances would Brewbase need to meet DISA STIG requirements rather than CIS Benchmark?
3. Write a PowerShell script that audits key CIS Windows Server 2025 controls: (a) SMBv1 disabled, (b) PowerShell Script Block Logging enabled, (c) WDigest UseLogonCredential is 0, (d) Account lockout threshold ≤ 3, (e) password minimum length ≥ 14. For each control, output: control name, current value, expected value, and Pass/Fail status. Run the script against two lab Windows servers and produce a combined HTML report.

## 13. Lesson summary

CIS Benchmarks provide consensus-based OS hardening controls in two levels: Level 1 (minimum baseline, all systems) and Level 2 (defense-in-depth, high-value systems). OpenSCAP automates CIS compliance scanning on Linux with HTML reports and can generate Ansible remediation playbooks. Microsoft Security Compliance Toolkit distributes pre-built GPOs aligned with CIS for Windows Server. Key controls — PermitRootLogin no, SMBv1 disabled, password policy, audit logging, unused services — have clear rationale and are automatable. Ansible's CIS playbook runs idempotently across the fleet; storing scan results in version control tracks compliance trends. Exceptions must be tracked with justification and expiry dates.

## 14. Further learning

- [CIS Benchmarks (free download)](https://www.cisecurity.org/cis-benchmarks/)
- [OpenSCAP / SCAP Security Guide](https://www.open-scap.org/)
- [Microsoft Security Compliance Toolkit](https://www.microsoft.com/en-us/download/details.aspx?id=55319)
- [Ansible CIS Benchmark roles (community)](https://galaxy.ansible.com/search?keywords=cis&order_by=-relevance)
