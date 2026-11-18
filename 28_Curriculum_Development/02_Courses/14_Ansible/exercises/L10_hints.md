# L10 Knowledge Check — Hints

1. Ansible Vault uses a symmetric encryption algorithm. The same standard used by the US government for classified data. What is it called, and what key size does Vault use?

2. `ansible-vault` has an `encrypt_string` subcommand. It encrypts a string and formats the output for pasting into a YAML file. What flag sets the variable name in the output?

3. A vault ID is a label. You use it with `--vault-id label@source`. Why is it useful to have separate IDs for dev and prod?

4. `no_log` is a task-level key. When set to `true`, what information is hidden from the terminal and log files?

5. `ansible.cfg` is usually in the project root and committed to git. Why is storing a vault password path there dangerous if someone gains read access to the file system?

6. The split pattern uses two files. One file is plain YAML (readable). The other is encrypted. What does the plain file contain — the secret value or a reference to it?

7. When a template renders a file containing passwords, Ansible's `--diff` output would show those passwords. What task-level key disables the diff for that specific task?

8. The lookup plugin for HashiCorp Vault / OpenBao is in a collection. What is the collection name?
