# LAB14 — Configure IIS for the Brewbase inventory API on Windows Server

## Goal

Configure a Windows Server evaluation VM for WinRM over HTTPS, install IIS and the ASP.NET Core Hosting Bundle, deploy the inventory-api placeholder, set a firewall rule and a registry setting, and apply updates.

## Prerequisites

- Windows Server 2025 (or 2022) evaluation VM with 4 GB RAM
- Hypervisor running on the control node machine
- ansible.windows collection installed

## Parts

### Part 1 — Enable WinRM on the Windows VM

On the Windows Server VM (PowerShell as Administrator):
```powershell
# Enable WinRM with HTTPS
$url = "https://raw.githubusercontent.com/ansible/ansible/devel/examples/scripts/ConfigureRemotingForAnsible.ps1"
$file = "$env:TEMP\WinRMSetup.ps1"
(New-Object System.Net.WebClient).DownloadFile($url, $file)
powershell.exe -ExecutionPolicy ByPass -File $file

# Verify
winrm enumerate winrm/config/listener
```

### Part 2 — Add Windows host to inventory

Create `inventory/host_vars/win-01.yml`:
```yaml
ansible_host: <windows-vm-ip>
ansible_user: Administrator
ansible_password: "{{ vault_win_admin_password }}"
ansible_connection: winrm
ansible_winrm_transport: ntlm
ansible_winrm_port: 5986
ansible_winrm_scheme: https
ansible_winrm_server_cert_validation: ignore
```

Encrypt the password:
```bash
ansible-vault encrypt_string --vault-id dev@prompt 'YourPassword123!' --name 'vault_win_admin_password'
```

Add `win-01` to your inventory under a `windows` group.

### Part 3 — Test connection

```bash
ansible windows -m ansible.windows.win_ping --vault-id dev@prompt
```

### Part 4 — Write the Windows playbook

Create `playbooks/windows.yml`:
```yaml
---
- name: Configure Windows web server
  hosts: windows
  vars:
    app_path: "C:\\inetpub\\brewbase-inventory"
    api_port: 8080

  tasks:
    - name: Install IIS
      ansible.windows.win_feature:
        name:
          - Web-Server
          - Web-Asp-Net45
          - NET-Framework-45-Core
        state: present
        include_management_tools: true

    - name: Create application directory
      ansible.windows.win_file:
        path: "{{ app_path }}"
        state: directory

    - name: Deploy placeholder index page
      ansible.windows.win_copy:
        content: "<html><body><h1>Brewbase Inventory API</h1></body></html>"
        dest: "{{ app_path }}\\index.html"

    - name: Set .NET performance registry key
      ansible.windows.win_regedit:
        path: 'HKLM:\SOFTWARE\Microsoft\.NETFramework'
        name: ThreadPoolMinThreads
        data: 50
        type: dword

    - name: Open firewall port
      community.windows.win_firewall_rule:
        name: "Brewbase Inventory API"
        localport: "{{ api_port }}"
        protocol: tcp
        direction: in
        action: allow
        state: present
        enabled: true

    - name: Ensure W3SVC (IIS) is running
      ansible.windows.win_service:
        name: W3SVC
        state: started
        start_mode: auto
```

### Part 5 — Run the playbook

```bash
ansible-playbook playbooks/windows.yml --vault-id dev@prompt
# Second run — confirm changed=0
ansible-playbook playbooks/windows.yml --vault-id dev@prompt
```

### Part 6 — Apply security updates (optional, maintenance window)

```bash
ansible windows -m ansible.windows.win_updates \
  -a "category_names=['SecurityUpdates'] reboot=false" -b
```

## Validation

- `ansible windows -m ansible.windows.win_ping` returns `pong`
- IIS is installed and W3SVC service running
- Application directory exists with the placeholder file
- Registry key set to 50
- Firewall rule allows port 8080
- Second playbook run reports `changed=0`

## Cleanup

```bash
ansible-playbook playbooks/windows_cleanup.yml  # or manually remove IIS and app files
```

## Review checklist

- [ ] WinRM HTTPS working (port 5986)
- [ ] `win_ping` succeeds
- [ ] IIS installed via `win_feature`
- [ ] Registry key set via `win_regedit`
- [ ] Second run reports `changed=0`
