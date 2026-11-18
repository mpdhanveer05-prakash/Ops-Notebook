# L14 Knowledge Check — Answers

1. **What two transport protocols can Ansible use to connect to Windows hosts?**
   WinRM (Windows Remote Management) over HTTPS on port 5986, and OpenSSH on port 22. The `ansible_connection` variable sets which one to use: `winrm` or `ssh`.

2. **Why should you never use WinRM over HTTP (port 5985)?**
   WinRM over HTTP does not encrypt the connection. Credentials and all remote commands travel in cleartext and can be intercepted by anyone with network access. Always use HTTPS (port 5986) which encrypts the session.

3. **What module installs Windows Server features (like IIS)?**
   `ansible.windows.win_feature` — sets the feature name and `state: present` to install or `state: absent` to remove. `include_management_tools: true` also installs management tools.

4. **What inventory variable sets the WinRM transport type?**
   `ansible_winrm_transport` — values: `ntlm` (local accounts), `kerberos` (domain), `certificate`, `credssp` (avoid unless required).

5. **What is the Windows equivalent of `ansible.builtin.copy`?**
   `ansible.windows.win_copy` — copies files from the control node to Windows managed nodes. Handles Windows path separators and line endings.

6. **What does `become: runas` do on Windows?**
   It runs the task as a different Windows user (similar to `run as` in Windows). The `become_user` variable specifies the target user account.

7. **What module manages Windows registry keys?**
   `ansible.windows.win_regedit` — sets `path` (registry path), `name` (value name), `data` (value data), and `type` (REG_DWORD, REG_SZ, etc.).

8. **What module applies Windows updates?**
   `ansible.windows.win_updates` — `category_names` specifies which update categories to apply, `reboot` controls whether to reboot after installation.
