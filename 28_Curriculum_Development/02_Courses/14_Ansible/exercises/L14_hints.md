# L14 Knowledge Check — Hints

1. Ansible connects to Linux over SSH. For Windows it has two options. One uses the Windows Remote Management protocol. The other uses a protocol you already know from Linux. What are they?

2. HTTP sends everything in plaintext. HTTPS encrypts it. WinRM has both an HTTP listener (port 5985) and an HTTPS listener (port 5986). Why is only the HTTPS one acceptable for production?

3. Installing a Windows Server role (like Web Server / IIS) requires a Windows-specific module. The `ansible.windows` collection has one that takes a feature name. What is it called?

4. The connection type is set with `ansible_connection`. The authentication method for WinRM is set with a different variable. What is it?

5. `ansible.builtin.copy` copies files on Linux. The `ansible.windows` collection has the Windows equivalent. It follows the same naming pattern. What is it?

6. Linux uses `become: sudo` to escalate privileges. Windows doesn't have sudo. What privilege escalation method does Windows use with Ansible?

7. The Windows registry is a hierarchical database of settings. The module that manages it is in the `ansible.windows` collection. What is its name?

8. `ansible.windows` has a module specifically for installing and managing Windows patches. What is it called?
