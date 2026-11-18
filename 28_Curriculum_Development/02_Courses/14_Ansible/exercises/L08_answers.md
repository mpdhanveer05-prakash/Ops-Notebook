# L08 Knowledge Check — Answers

1. **What is the difference between `UNREACHABLE` and `FAILED` in a PLAY RECAP?**
   `UNREACHABLE` means Ansible could not connect to the host (SSH timeout, refused, wrong host key, wrong user). `FAILED` means Ansible connected and ran the module but the module returned a failure (exit code != 0, error condition, etc.).

2. **What verbosity flag shows the actual SSH command Ansible executes?**
   `-vvv` (three v's). It shows the full SSH command line. `-vvvv` adds OpenSSH's own debug output.

3. **A task with `register: result` fails. What key in `result` tells you the return code?**
   `result.rc` — the integer return code from the command. `0` = success; non-zero = failure.

4. **How do you make a shell task not report `changed` on every run?**
   Add `changed_when: false` if the task never makes a change (read-only). Or use a condition: `changed_when: result.rc == 1` based on the registered output.

5. **A handler is never firing even though the config task runs. What is the most likely cause?**
   The config task is reporting `ok` (not `changed`) because the state already matches. Handlers only fire when notified by a task that reports `changed`. Check if the config file is already in the correct state.

6. **What does `debugger: on_failed` do?**
   It drops into an interactive REPL when the task fails, allowing you to inspect and modify task arguments and variables before retrying. Commands: `p task.args`, `p task_vars`, `u` (update/retry), `c` (continue), `q` (quit).

7. **What callback plugin shows how long each task took?**
   `profile_tasks` — enable with `ANSIBLE_STDOUT_CALLBACK=profile_tasks` or `stdout_callback = profile_tasks` in ansible.cfg.

8. **What command removes a stale host key from known_hosts?**
   `ssh-keygen -R <hostname_or_ip>` removes the entry. Then use `ssh-keyscan -H <ip> >> ~/.ssh/known_hosts` to add the new key.
