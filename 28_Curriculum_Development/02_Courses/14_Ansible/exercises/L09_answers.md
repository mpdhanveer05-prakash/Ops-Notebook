# L09 Knowledge Check — Answers

1. **What is the difference between `defaults/main.yml` and `vars/main.yml` in a role?**
   `defaults/main.yml` has the lowest variable precedence — inventory, group_vars, play vars, and extra vars all override it. It is the role's public interface: document all these variables for callers. `vars/main.yml` has high precedence (overrides inventory and group_vars). It is for internal role constants that callers should not change.

2. **What command creates a role skeleton directory structure?**
   `ansible-galaxy role init roles/rolename` — creates the full directory structure with placeholder files.

3. **What does `argument_specs` do?**
   It defines the input schema for the role in `meta/argument_specs.yml`. Ansible validates the caller's variables against the schema at parse time (before any task runs) and raises a clear error if a required variable is missing or has the wrong type.

4. **When should you use `include_role` instead of `import_role`?**
   Use `include_role` when the role is inside a `loop` or a `when` conditional that must be evaluated at runtime, or when you need to include a role with dynamic variable names. `import_role` is static (processed at parse time) and is preferred in most other cases.

5. **What is a collection and what can it contain?**
   A collection is a versioned bundle distributed through Ansible Galaxy or a private Automation Hub. It can contain roles, modules (plugins), inventory plugins, callback plugins, and documentation.

6. **What file pins collection versions for a project?**
   `requirements.yml` — lists collections and roles with their sources and version constraints.

7. **What command installs roles and collections from that file?**
   `ansible-galaxy install -r requirements.yml` for roles. `ansible-galaxy collection install -r requirements.yml` for collections. The `-r` flag processes both when both sections are present.

8. **What is an FQCN for a role and when is it required?**
   A Fully Qualified Collection Name for a role is `namespace.collection.rolename`, e.g. `brewbase.platform.webserver`. It is required when the role is inside a collection and you reference it from outside the collection.
