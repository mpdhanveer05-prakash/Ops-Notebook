# L11 Knowledge Check — Solution

**Q1:** Inventory plugins use the standard API and YAML config — the modern approach. Legacy scripts are deprecated executables.

**Q2:** `keyed_groups` creates groups named `prefix_value`. E.g. `prefix: env` with value `prod` creates group `env_prod`.

**Q3:** `compose` sets connection variables like `ansible_host` from the inventory source data using Jinja2 expressions.

**Q4:** `Defaults requiretty` in sudoers blocks TTY-less sudo. Fix: `Defaults !requiretty` for the ansible user.

**Q5:** `fact_caching_connection = /path/to/cache` sets the directory. Files named `<hostname>` are written there.

**Q6:** Forks > host count has no effect — Ansible only uses as many forks as there are hosts. Setting forks=100 on 20 hosts is the same as forks=20.

**Q7:** `ansible-inventory --list` outputs full JSON.

**Q8:** `gather_subset: ["min"]` — hostname, OS family, distribution, Python path.
