# L11 Knowledge Check — Hints

1. Both give Ansible a list of hosts. One uses a standard Python plugin API and YAML config. The other is any executable that outputs JSON. Which is the modern approach?

2. `keyed_groups` reads an attribute from each host. For each unique value, it creates a group. What does the `prefix` option add to the group names?

3. `compose` assigns variable values. The right-hand side is a Jinja2 expression evaluated against the host's data from the inventory source. What kind of variable is `ansible_host`?

4. SSH pipelining sends commands without creating a temp file on the target. This is faster but requires sudo to run without a TTY. What sudoers directive blocks TTY-less sudo?

5. `fact_caching` stores facts between runs. `jsonfile` stores them as files. Where does it store them, and what configuration key controls that path?

6. `forks` controls parallelism. The default is very conservative. What would happen if you set it to 100 on a fleet of 20 hosts?

7. You suspect some hosts are missing from a group. What `ansible-inventory` flag gives you the complete JSON output you can search through?

8. You want only hostname and OS family facts, nothing else. What `gather_subset` list achieves this?
