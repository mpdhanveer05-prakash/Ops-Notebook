# L12 Knowledge Check — Hints

1. ansible-lint profiles go from `min` (least strict) to `production` (most strict). What does the strictest profile enforce that `basic` leaves unchecked?

2. `noqa` suppresses a rule for one line. It goes in a YAML comment after the task. What additional text should follow the rule name?

3. Molecule runs the role twice. The second run should produce no changes. What does it mean for a role if the second run shows `changed=1`?

4. Running systemd services inside containers requires a special image. What must PID 1 in the container be for systemd service management to work?

5. `molecule test` runs everything and destroys containers at the end. What command applies the role to already-running containers without destroying them?

6. The default Molecule verifier writes tests in which language/format?

7. `molecule.yml` has a `platforms:` list. Each entry is a container definition. Add a second entry with the Rocky Linux 9 image. What key sets the image name?

8. You want to run the entire Molecule test cycle from create to destroy in one command. What is it?
