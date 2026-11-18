# L02 Knowledge Check — Answers

1. **What is the difference between `ansible-core` and the community `ansible` package?**
   `ansible-core` contains only the execution engine, CLI tools, and built-in modules (`ansible.builtin.*`). The community `ansible` package bundles ansible-core with over 85 additional collections. For reproducible deployments, install ansible-core and declare the specific collections you need in `requirements.yml`.

2. **Why is `pipx` preferred over `pip install --user ansible`?**
   pipx installs each application in its own isolated virtual environment, preventing dependency conflicts with other Python tools. It still makes the commands available globally. `pip install --user` puts everything into the shared user site-packages, which can cause version conflicts between tools.

3. **What is the ansible.cfg search order (highest priority first)?**
   1. `$ANSIBLE_CONFIG` environment variable path
   2. `./ansible.cfg` in the current working directory
   3. `~/.ansible.cfg` in the home directory
   4. `/etc/ansible/ansible.cfg`

4. **What command shows which ansible.cfg file is in use?**
   `ansible --version` — the output includes `config file = /path/to/ansible.cfg`

5. **What are `group_vars` and `host_vars` and where do you put them?**
   `group_vars/` is a directory where each file is named after a group and contains variables that apply to all hosts in that group. `host_vars/` is a directory where each file is named after a specific host. Both directories are placed next to the inventory file or in the playbook directory.

6. **What does `ansible-inventory --graph` output?**
   A tree representation of the inventory showing the group hierarchy and which hosts belong to which groups. Example:
   ```
   @all:
     |--@dev:
     |  |--@web:
     |  |  |--web-01
     |  |  |--web-02
     |  |--@db:
     |  |  |--db-01
   ```

7. **What connection variable sets the SSH private key path?**
   `ansible_ssh_private_key_file` — can be set in `group_vars/all.yml`, in the inventory, or in `ansible.cfg` as `private_key_file`.

8. **What command pings all hosts in the inventory?**
   `ansible all -m ansible.builtin.ping`
