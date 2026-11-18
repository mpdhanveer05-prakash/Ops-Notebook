# L10 Knowledge Check — Answers

1. **What encryption algorithm does Ansible Vault use?**
   AES-256 (Advanced Encryption Standard with a 256-bit key).

2. **What command encrypts a single string value for use in a YAML file?**
   `ansible-vault encrypt_string 'my-secret' --name 'vault_my_variable'` — outputs the variable assignment with the encrypted value in `!vault |` block format, ready to paste into a YAML file.

3. **What is a vault ID and why use multiple vault IDs?**
   A vault ID is a label attached to an encrypted value or file that identifies which password should be used to decrypt it (e.g. `dev`, `prod`). Multiple vault IDs allow different passwords for dev and prod secrets in the same repository, so a developer with the dev password cannot decrypt production secrets.

4. **What does `no_log: true` on a task suppress?**
   It suppresses all task output — arguments, stdout, stderr, and diff — from being shown in the terminal and from being written to Ansible log files. Use it for any task that handles passwords, tokens, or other secret values.

5. **Why should the vault password never be stored in `ansible.cfg`?**
   `ansible.cfg` is typically committed to version control. If the vault password is stored there (e.g. as `vault_password_file = ~/.vault_pass`), anyone with access to the repository and the file system can decrypt all vault content. Keep vault passwords outside the repository.

6. **What is the variable file split pattern?**
   Two files per group or host: `vars.yml` (unencrypted, in git) contains variable names that reference the vault variables: `db_password: "{{ vault_db_password }}"`. `vault.yml` (encrypted, in git) contains the actual secret values: `vault_db_password: secretvalue`. The structure is visible; the values are encrypted.

7. **What does `diff: false` on a template task prevent?**
   It prevents Ansible from showing the before/after diff of the file content, which would reveal the secret values written into the templated file.

8. **What lookup plugin retrieves secrets from HashiCorp Vault or OpenBao?**
   `community.hashi_vault.hashi_vault` — the lookup syntax is `lookup('community.hashi_vault.hashi_vault', 'secret=path:key url=http://vault:8200 token=...')`.
