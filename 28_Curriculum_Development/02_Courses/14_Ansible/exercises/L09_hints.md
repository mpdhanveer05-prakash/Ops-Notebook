# L09 Knowledge Check — Hints

1. Both files hold variables for a role. The key difference is precedence. Which one can be overridden by inventory variables? Which one takes priority over inventory?

2. `ansible-galaxy` has a `role` subcommand with an `init` action. What argument tells it where to create the skeleton?

3. `argument_specs` lives in `meta/argument_specs.yml`. What does Ansible do with it when you run the playbook?

4. `import_role` is static — processed when the playbook is parsed. What problem does this cause when you try to use it inside a `loop`?

5. A collection is a bundle. What types of Ansible content can it bundle?

6. You want all collaborators to install the same collection versions. Where do you record those versions in a file that gets committed to git?

7. `ansible-galaxy` installs both roles and collections. What flag points it to a requirements file?

8. A role inside a collection called `brewbase.platform`. The role is named `webserver`. What is its FQCN?
