# L07 Knowledge Check — Hints

1. `serial` controls how many hosts Ansible processes in a single batch. If you set it to 1, how many hosts complete the full play before the next host starts?

2. You need a task to run only once across all hosts. `run_once` does that. But if you also need it to run on a specific host (like the first DB host), what do you combine it with?

3. A `block` runs tasks. A `rescue` runs tasks under what condition? What does `always` add?

4. By default Ansible skips failed hosts but continues on healthy ones. What play-level key changes this so a single failure stops everything?

5. `retries` re-runs on failure. `until` re-runs based on a condition you evaluate against the registered result. When would you use `until` instead of just relying on the module's own retry behaviour?

6. A task in a play runs against `web-01`. You need that specific step to execute on `lb-01` instead. What key in the task achieves this?

7. `loop_control` has a `label` key. Set it to `{{ item.name }}`. What does this change in the Ansible output?

8. `max_fail_percentage: 25` stops the play if too many hosts fail. What number of hosts out of 8 would trigger this threshold?
