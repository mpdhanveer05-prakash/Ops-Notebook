# L01 Knowledge Check — Answers

1. **What is configuration drift and what causes it?**
   Configuration drift is the accumulation of differences between the declared or intended state of a server and its actual state. It is caused by manual changes, ad-hoc fixes, package auto-updates, and undocumented edits that are not tracked or replicated to other servers.

2. **What does idempotence mean for a configuration management task?**
   Idempotence means running the same task multiple times produces the same result as running it once. The task checks the current state before making any change and skips the change if the state already matches the desired state.

3. **Name the two transport protocols Ansible uses to reach managed nodes.**
   SSH (for Linux/Unix nodes) and WinRM over HTTPS (for Windows nodes). OpenSSH on Windows is also supported as an alternative transport.

4. **What is the difference between a module and a plugin in Ansible?**
   A module is a unit of work that runs on the managed node (installs a package, writes a file, restarts a service). A plugin extends Ansible's own behaviour on the control node — inventory plugins discover hosts, callback plugins format output, connection plugins handle transport.

5. **Why does Ansible require Python on the managed node?**
   Ansible transfers small Python programs (modules) to the managed node, executes them there, and reads the JSON output. Without a Python interpreter on the managed node, the modules cannot run. The `raw` and `script` modules are exceptions — they do not require Python.

6. **What is the difference between the push model and the pull model?**
   In the push model, the control node initiates the connection and pushes changes to managed nodes (Ansible). In the pull model, an agent on each managed node periodically connects to a central server and pulls its configuration catalog (Puppet, Chef).

7. **A shell script creates a user with `useradd`. Why is this not idempotent?**
   The `useradd` command fails with an error if the user already exists. It does not check whether the user exists before attempting to create it. Running the script a second time produces an error exit code and may leave side effects (duplicate MOTD lines, unnecessary service restarts).

8. **What command would you run to preview what an Ansible playbook would change without actually changing anything?**
   `ansible-playbook site.yml --check --diff` — `--check` enables dry-run mode (no changes applied), `--diff` shows the before/after content of files that would be changed.
