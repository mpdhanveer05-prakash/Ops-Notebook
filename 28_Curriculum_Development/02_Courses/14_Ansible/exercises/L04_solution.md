# L04 Knowledge Check — Solution

**Q1:** A handler runs once at play end, only if at least one task notified it and reported `changed`. If no task changes, the handler never runs.

**Q2:** Tasks run unconditionally in order. Handlers run only when notified by a changed task, deferred to play end.

**Q3:** `notify: handler name` queues the named handler to run at play end if the task reports `changed`. No change = handler not queued.

**Q4:** `ansible-playbook site.yml --tags config`

**Q5:** Add `changed_when: false` for tasks that never change state. Or use `register:` and `changed_when: result.stdout != ""` etc. to base it on actual output.

**Q6:** `--syntax-check` validates YAML structure and playbook syntax. It does NOT connect to hosts, run modules, or verify that collections/modules are installed.

**Q7:** `gather_facts: false` skips the `setup` module. Use it when no facts are needed and speed matters. Saves a few seconds per host — significant at scale.

**Q8:** `--step` — interactive one-task-at-a-time execution with y/n/c per task.
