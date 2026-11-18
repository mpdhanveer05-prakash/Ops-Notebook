# L09 Knowledge Check — Solution

**Q1:** `defaults/` = low precedence, public interface, overridable by callers. `vars/` = high precedence, internal constants, should not be overridden.

**Q2:** `ansible-galaxy role init roles/webserver`

**Q3:** `argument_specs` validates role inputs at parse time. Missing required vars or wrong types fail fast with a clear error before any task runs.

**Q4:** `import_role` is processed at parse time — the role cannot depend on runtime loop values. Use `include_role` inside loops.

**Q5:** Roles, modules (plugins), inventory plugins, callback plugins, filter plugins, documentation.

**Q6:** `requirements.yml` — commit it to version control.

**Q7:** `ansible-galaxy install -r requirements.yml` (roles) or `ansible-galaxy collection install -r requirements.yml` (collections).

**Q8:** `brewbase.platform.webserver`
