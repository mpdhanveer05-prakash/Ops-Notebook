---
id: C14-L14
title: "Managing Windows hosts"
course: C14
module: C14-M5
lesson_number: 14
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

# Managing Windows hosts

## 1. Lesson introduction

Ansible manages Windows hosts using WinRM over HTTPS or OpenSSH, with PowerShell-based modules instead of Python-based ones. The `ansible.windows` and `community.windows` collections provide Windows-native equivalents for most Linux modules: `win_package`, `win_service`, `win_copy`, `win_regedit`, and `win_updates`.

This lesson prepares a Windows Server evaluation VM for Ansible management, deploys the Brewbase inventory-api as an IIS-hosted ASP.NET Core application, and covers WinRM authentication options and common connection failures.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Write roles with group_vars and variables | C14-L09 |
| Understand Windows Server basics | C03-L17 |
| Use PowerShell for basic administration | C07-L14 |

## 3. Learning objectives

After this lesson you will be able to:

- Prepare a Windows Server host for Ansible over WinRM (HTTPS) or OpenSSH
- Configure Windows features, services, files, registry settings, and updates with the `ansible.windows` and `community.windows` collections
- Use `become: runas` and PowerShell-based modules
- Diagnose common WinRM and SSH connection failures

## 4. Conceptual explanation

### Connection options for Windows

| Transport | Port | Auth options | Notes |
|---|---|---|---|
| `winrm` over HTTPS | 5986 | NTLM, Kerberos, Certificate | Most common; requires WinRM enabled and cert |
| `psrp` | 5986 | Same as winrm | PowerShell Remoting Protocol; more efficient |
| `ssh` | 22 | Key, password | Requires OpenSSH on Windows; works well for most tasks |

**Never use WinRM over HTTP** (port 5985) — credentials travel in cleartext.

### Enabling WinRM over HTTPS

```powershell
# Run on the Windows host (PowerShell as Administrator)
# Using Ansible's provided setup script:
$url = "https://raw.githubusercontent.com/ansible/ansible/devel/examples/scripts/ConfigureRemotingForAnsible.ps1"
$file = "$env:TEMP\ConfigureRemotingForAnsible.ps1"
(New-Object -TypeName System.Net.WebClient).DownloadFile($url, $file)
powershell.exe -ExecutionPolicy ByPass -File $file
```

This creates a self-signed certificate, enables HTTPS WinRM listener on port 5986, and configures the firewall.

### Authentication

| Method | Use when |
|---|---|
| NTLM | Local accounts; default; works without domain |
| Kerberos | Domain accounts; requires Kerberos setup on control node |
| Certificate | Machine auth; no password; best for automation |
| CredSSP | Multi-hop; security risk — avoid unless required |

### inventory variables for Windows

```yaml
# inventory/host_vars/win-01.yml
ansible_host: 192.168.64.20
ansible_user: Administrator
ansible_password: "{{ vault_win_password }}"
ansible_connection: winrm
ansible_winrm_transport: ntlm
ansible_winrm_server_cert_validation: ignore   # for self-signed certs
ansible_winrm_port: 5986
ansible_winrm_scheme: https
```

### Key windows modules

| Module | Purpose |
|---|---|
| `ansible.windows.win_feature` | Install/remove Windows features (IIS, Hyper-V, etc.) |
| `ansible.windows.win_service` | Manage Windows services |
| `ansible.windows.win_copy` | Copy files to Windows hosts |
| `ansible.windows.win_template` | Template files using Jinja2 |
| `ansible.windows.win_regedit` | Manage registry keys and values |
| `ansible.windows.win_updates` | Apply Windows updates |
| `ansible.windows.win_package` | Install MSI/EXE packages |
| `ansible.windows.win_user` | Manage local users |
| `ansible.windows.win_shell` | Run PowerShell commands |
| `ansible.windows.win_powershell` | Run PowerShell with structured return |

### Key terms

| Term | Definition |
|---|---|
| WinRM | Windows Remote Management protocol used by Ansible for Windows |
| PSRP | PowerShell Remoting Protocol; more efficient than raw WinRM |
| NTLM | Windows authentication protocol for local accounts |
| Kerberos | Domain authentication protocol |
| `become: runas` | Windows privilege escalation (run as different user) |
| DSC | Desired State Configuration — Windows-native CM used by `win_dsc` |

## 5. Architecture and working principles

```mermaid
%% C14-D09
graph LR
    CN[Control Node<br/>Linux / macOS / WSL2]
    WM[WinRM HTTPS<br/>port 5986]
    SS[OpenSSH<br/>port 22]
    WIN[Windows Server 2025<br/>ansible.windows modules]
    PS[PowerShell<br/>module execution]
    CN -->|winrm transport| WM
    CN -->|ssh transport| SS
    WM --> WIN
    SS --> WIN
    WIN --> PS
    PS -->|JSON result| CN
```

## 6. Real-world engineering examples

**Brewbase inventory-api on IIS:** The inventory-api is built as an ASP.NET Core application and hosted in IIS. The Ansible role installs the Web Server (IIS) feature with `win_feature`, installs the ASP.NET Core Hosting Bundle with `win_package`, copies the application files with `win_copy`, creates an IIS site with `win_iis_website`, and opens the firewall port.

**Registry setting for performance:** A registry key controls the .NET thread pool size for the inventory-api. The `win_regedit` module sets `HKLM:\SOFTWARE\Microsoft\.NETFramework\ThreadPoolMin` to `50`, idempotently.

## 7. Technical demonstration

```yaml
# roles/windows_web/tasks/main.yml
---
- name: Install IIS
  ansible.windows.win_feature:
    name: Web-Server
    state: present
    include_management_tools: true

- name: Install ASP.NET Core Hosting Bundle
  ansible.windows.win_package:
    path: "{{ aspnetcore_hosting_bundle_url }}"
    product_id: "{ASP.NET Core Hosting Bundle GUID}"
    state: present
    arguments: /quiet /norestart

- name: Create application directory
  ansible.windows.win_file:
    path: "{{ app_path }}"
    state: directory

- name: Copy application files
  ansible.windows.win_copy:
    src: "{{ local_app_path }}/"
    dest: "{{ app_path }}"
  notify: restart inventory-api

- name: Set registry key for .NET thread pool
  ansible.windows.win_regedit:
    path: 'HKLM:\SOFTWARE\Microsoft\.NETFramework'
    name: ThreadPoolMin
    data: 50
    type: dword

- name: Configure firewall rule
  community.windows.win_firewall_rule:
    name: "Brewbase Inventory API"
    localport: "{{ api_port }}"
    protocol: tcp
    direction: in
    action: allow
    state: present
    enabled: true

- name: Ensure IIS is running
  ansible.windows.win_service:
    name: W3SVC
    state: started
    start_mode: auto
```

```bash
# Test connection to Windows host
ansible win -m ansible.windows.win_ping

# Check Windows version
ansible win -m ansible.windows.win_command -a "ver"

# Install updates (can take a long time)
ansible win -m ansible.windows.win_updates -a "category_names=['SecurityUpdates'] reboot=true" -b
```

## 8. Hands-on lab

**Lab C14-LAB14:** Configure IIS for the Brewbase inventory API on Windows Server.

See `labs/LAB14_Configure_IIS_for_the_Brewbase_inventory_API/README.md`.

**Goal:** Configure a Windows Server evaluation VM for WinRM over HTTPS, install IIS and the ASP.NET Core Hosting Bundle, deploy the inventory-api, set a firewall rule, and apply updates.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| WinRM HTTP (not HTTPS) | Credentials exposed | Always use HTTPS port 5986 |
| `cert_validation: ignore` in production | Security risk | Install a trusted cert or add the self-signed cert to the trust store |
| Wrong `ansible_user` format | Auth failure | Use `Administrator` not `.\Administrator` for NTLM |
| Become with NTLM | CredSSP warning | Use `ansible_winrm_transport: credssp` only as last resort; prefer local admin account |
| `requiretty` equivalent | N/A on Windows | Windows does not have this restriction |

## 10. Best practices

- Use HTTPS WinRM (port 5986), never plain HTTP
- Encrypt Windows credentials with Ansible Vault
- Prefer OpenSSH on Windows when available (simpler, same key-based auth as Linux)
- Use `ansible.windows.win_package` with `product_id` for idempotent MSI installs
- Schedule updates with `win_updates` during maintenance windows, with `reboot: false` during the working day

## 11. Knowledge check

1. What two transport protocols can Ansible use to connect to Windows hosts?
2. Why should you never use WinRM over HTTP (port 5985)?
3. What module installs Windows Server features (like IIS)?
4. What inventory variable sets the WinRM transport type?
5. What is the Windows equivalent of `ansible.builtin.copy`?
6. What does `become: runas` do on Windows?
7. What module manages Windows registry keys?
8. What module applies Windows updates?

## 12. Practical assignment

1. Enable WinRM HTTPS on a Windows Server evaluation VM using the Ansible setup script.
2. Add the Windows host to your inventory with WinRM connection variables.
3. Test the connection: `ansible win -m ansible.windows.win_ping`.
4. Write a playbook that installs IIS, creates a directory, copies a file, and sets a registry key.
5. Run the playbook twice and confirm the second run reports `changed=0`.

## 13. Lesson summary

Ansible connects to Windows hosts via WinRM over HTTPS (port 5986) or OpenSSH. The `ansible.windows` collection provides Windows-native modules: `win_feature` (Windows features), `win_service` (services), `win_copy` (files), `win_regedit` (registry), and `win_updates` (patches). Authentication is NTLM for local accounts or Kerberos for domain accounts. The same idempotence principles apply: modules check current state and only make changes when needed. The second run should report `changed=0`.

## 14. Further learning

- Ansible docs: "Windows guides"
- ansible.windows collection documentation
- community.windows collection documentation
- C07: PowerShell — Windows administration
