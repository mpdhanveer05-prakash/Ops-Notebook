# L02 Knowledge Check — Solution

**Q1:** `ansible-core` is the minimal engine. The `ansible` package adds 85+ collections. Use `ansible-core` + explicit `requirements.yml` for reproducibility.

**Q2:** pipx gives each tool its own venv. No dependency conflicts. `pip install --user` shares the user site-packages and breaks when tools need incompatible library versions.

**Q3:** Search order: (1) `$ANSIBLE_CONFIG`, (2) `./ansible.cfg`, (3) `~/.ansible.cfg`, (4) `/etc/ansible/ansible.cfg`.

**Q4:** `ansible --version` — look for the `config file =` line in the output.

**Q5:** Create `group_vars/web.yml` next to the inventory. Ansible automatically loads it for all hosts in the `web` group.

**Q6:** `ansible-inventory --graph` prints a tree. `@all` is the root group. `@` prefixes group names. Hosts appear without a prefix.

**Q7:** `ansible_ssh_private_key_file` — set it in `group_vars/all.yml` or in `ansible.cfg` as `private_key_file`.

**Q8:** `ansible all -m ansible.builtin.ping`
