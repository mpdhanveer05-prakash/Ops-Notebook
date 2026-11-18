# L08 Knowledge Check — Solution

**Q1:** `UNREACHABLE` = SSH/network failure, never connected. `FAILED` = connected, module ran, but returned failure.

**Q2:** `-vvv` shows the SSH command line. `-vvvv` adds OpenSSH debug output.

**Q3:** `result.rc` — integer return code. 0 = success.

**Q4:** `changed_when: false` for never-changing tasks. Or `changed_when: result.stdout != ""` etc.

**Q5:** Handler does not fire — it only queues when the notifying task reports `changed`.

**Q6:** `debugger: on_failed` opens interactive REPL when the task fails. Commands: `p`, `u`, `c`, `q`.

**Q7:** `profile_tasks` callback. Set `ANSIBLE_STDOUT_CALLBACK=profile_tasks`.

**Q8:** `ssh-keygen -R <ip>` removes the stale entry from `~/.ssh/known_hosts`.
