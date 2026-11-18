# L14 Knowledge Check — Solution

**Q1:** WinRM (`winrm` or `psrp`) and OpenSSH (`ssh`). Set `ansible_connection: winrm` or `ansible_connection: ssh`.

**Q2:** HTTP sends credentials and commands in cleartext. Network sniffers can capture them. HTTPS encrypts the session.

**Q3:** `ansible.windows.win_feature` — e.g. `name: Web-Server state: present include_management_tools: true`.

**Q4:** `ansible_winrm_transport` — values: `ntlm`, `kerberos`, `certificate`, `credssp`.

**Q5:** `ansible.windows.win_copy`

**Q6:** `become: runas` with `become_user` specifying the target Windows user.

**Q7:** `ansible.windows.win_regedit`

**Q8:** `ansible.windows.win_updates`
