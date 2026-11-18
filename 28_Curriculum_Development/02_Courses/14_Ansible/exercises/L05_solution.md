# L05 Knowledge Check — Solution

**Q1:** Extra vars (`-e`/`--extra-vars`) — highest precedence. Overrides everything.

**Q2:** `ansible.builtin.setup` — runs automatically unless `gather_facts: false`.

**Q3:** `{{ ansible_facts['default_ipv4']['address'] }}` or `{{ ansible_default_ipv4.address }}` (injected form).

**Q4:** `register: varname` saves the full task result dict (rc, stdout, stderr, changed, failed) into `varname` for use in later tasks and conditionals.

**Q5:** `hostvars` magic variable. Access another host: `hostvars['db-01']['db_port']`.

**Q6:** `gather_subset: ["!all", "network"]` — `!all` disables all categories, `network` re-enables only network facts. Faster than full fact gathering.

**Q7:** `-e db_port=5433` wins. Extra vars always override.

**Q8:** `{{ myvar | mandatory }}` causes the play to fail with a clear error if `myvar` is undefined or empty.
