# L07 Knowledge Check — Solution

**Q1:** `serial: 1` processes one host at a time. Full play completes on host 1 before starting on host 2.

**Q2:** Combine `run_once: true` with `delegate_to: "{{ groups['db'][0] }}"`. Or use `when: inventory_hostname == groups['db'][0]`.

**Q3:** `block` = normal task group. `rescue` = runs only if a block task fails. `always` = runs regardless.

**Q4:** `any_errors_fatal: true` at play level stops all hosts immediately when any host fails.

**Q5:** `until` polls until a condition is met — good for health checks where you want to wait for a service to become ready, not just retry on failure.

**Q6:** `delegate_to: lb-01` in the task runs it on `lb-01` while variables from the current host are still accessible.

**Q7:** Shows `item.name` in the task output instead of the full item dictionary — cleaner logs.

**Q8:** 25% of 8 = 2 hosts. If 3 or more hosts fail, the play stops.
