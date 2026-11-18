# L07 Knowledge Check — Answers

1. **What does `serial: 1` do in a play?**
   It processes hosts one at a time instead of all in parallel. The entire play runs to completion on the first host before starting on the second. This enables rolling deployments.

2. **How do you run a task only on the first host in the `db` group?**
   Use `run_once: true` with `delegate_to: "{{ groups['db'][0] }}"`. Or add a `when: inventory_hostname == groups['db'][0]` condition.

3. **What is the difference between `block` and `rescue`?**
   `block` groups tasks that run normally. `rescue` contains tasks that run only if a task in the `block` fails. `always` runs regardless of success or failure.

4. **What does `any_errors_fatal: true` do?**
   If any host fails a task, Ansible immediately stops the play on all hosts (not just the failing host). Without it, Ansible continues on hosts that have not failed.

5. **How does `until` differ from a standard retry?**
   A standard `retries` on a module re-runs the module on failure up to N times. `until` re-runs the task until a condition on the registered result is true (regardless of whether the task fails). It is used for polling — the task may succeed (HTTP 200 or 404) but you keep retrying until you get a specific status.

6. **What does `delegate_to` do?**
   It runs the task on a different host than the host currently being processed. The task runs on the delegate host but the variables from the current host are still used.

7. **In a `loop`, how do you limit the output to show only the item's `name` key?**
   ```yaml
   loop_control:
     label: "{{ item.name }}"
   ```

8. **What is `max_fail_percentage` and when would you set it to 25?**
   It is the maximum percentage of hosts in the play that may fail before Ansible aborts the play. Setting it to 25 means: if more than 25% of hosts fail, stop the play. Useful for staged rollouts where you want to prevent a bad change from reaching the entire fleet.
