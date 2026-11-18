# L05 Knowledge Check — Answers

1. **Which variable source has the highest precedence?**
   Extra vars passed on the command line with `-e` or `--extra-vars`. They override everything else, including role defaults, group_vars, host_vars, play vars, and set_fact.

2. **What module collects system facts at play start?**
   `ansible.builtin.setup` — it runs automatically at the start of every play unless `gather_facts: false` is set.

3. **How do you access the primary IP address of a host from its facts?**
   `{{ ansible_facts['default_ipv4']['address'] }}` or the injected form `{{ ansible_default_ipv4.address }}`.

4. **What does `register` do with a task result?**
   It saves the task's return value (a dictionary with `rc`, `stdout`, `stderr`, `changed`, `failed`, etc.) into a named variable for use in later tasks or conditionals.

5. **What magic variable holds variables for every host in the inventory?**
   `hostvars` — a dictionary keyed by inventory hostname. `hostvars['db-01']['ansible_facts']['hostname']` reads db-01's hostname from any other host.

6. **What does `gather_subset: ["!all", "network"]` do?**
   It tells `setup` to skip all fact categories except network facts. `!all` disables the default collection; `network` re-enables only the network subset. This reduces play startup time on hosts with many interfaces or packages.

7. **If `db_port` is `5432` in group_vars and `5433` with `-e db_port=5433`, which value wins?**
   `5433` from `-e` wins. Extra vars have the highest precedence (priority 8) and override all other sources.

8. **What filter makes a task fail if a variable is not defined?**
   `{{ db_password | mandatory }}` — Ansible raises an error and stops the play if `db_password` is undefined or empty.
