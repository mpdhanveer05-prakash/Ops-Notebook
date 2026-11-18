# L11 Knowledge Check — Answers

1. **What is the difference between an inventory plugin and a legacy inventory script?**
   An inventory plugin is a Python module that uses the standard Ansible plugin API, returns a structured Python object, and is configured via YAML files. A legacy inventory script is any executable that returns JSON on stdout (e.g. `--list` and `--host` flags). Plugins are the current standard; scripts are deprecated for most use cases.

2. **What does `keyed_groups` do in a constructed inventory plugin?**
   It automatically creates groups named from the value of a specific host attribute. For example, `keyed_groups: [{key: labels.env, prefix: env}]` creates groups `env_dev`, `env_prod`, etc. based on the `env` label value.

3. **What does `compose` do in a constructed inventory plugin?**
   It assigns variable values to hosts by evaluating Jinja2 expressions over the host's data. For example: `ansible_host: networks.bridge.IPAddress` sets the connection IP from the container's network information.

4. **Why might `pipelining = True` break sudo on some hosts?**
   Pipelining combines SSH operations and avoids creating a temporary file on the target. This requires sudo to work without a TTY. Many default sudoers configurations include `Defaults requiretty`, which prevents sudo from running without a terminal. Fix by adding `Defaults !requiretty` to sudoers for the ansible user.

5. **What does `fact_caching = jsonfile` do?**
   It stores gathered facts as JSON files on disk at the path specified by `fact_caching_connection`. On subsequent runs, Ansible uses the cached facts instead of running `setup` on each host, significantly speeding up large-fleet runs.

6. **What is the default `forks` value and why would you change it?**
   Default is `5`. Increase it (e.g. to 20 or 50) to process more hosts in parallel, reducing total run time. Limited by the control node's CPU, memory, and network bandwidth.

7. **What command shows the inventory as a JSON structure for debugging?**
   `ansible-inventory -i inventory/ --list` — returns the full JSON structure including all hosts, groups, variables, and metadata.

8. **What `gather_subset` value collects only the minimum facts needed?**
   `gather_subset: ["min"]` — collects hostname, OS family, distribution, and Python interpreter path. Much faster than the default full fact collection.
