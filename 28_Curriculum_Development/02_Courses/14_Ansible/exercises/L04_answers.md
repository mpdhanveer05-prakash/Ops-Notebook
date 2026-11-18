# L04 Knowledge Check — Answers

1. **What is a handler and when does it run?**
   A handler is a task defined in the `handlers:` section of a play. It runs once at the end of the play, only if at least one task notified it during that play. It does not run if no task notified it, and it runs only once even if notified by multiple tasks.

2. **What is the difference between a task and a handler?**
   A task runs unconditionally in order. A handler runs only when triggered by a `notify` from a task that reported `changed`. Handlers run after all tasks complete, not inline.

3. **What does `notify` do in a task?**
   `notify` registers the named handler to run at the end of the play if the task reports `changed`. If the task reports `ok` (no change), the handler is not queued.

4. **How do you run only tasks tagged `config` in a playbook?**
   `ansible-playbook site.yml --tags config`

5. **Why does a `shell` task always report `changed` and how do you fix it?**
   Ansible cannot know whether a shell command made a change, so it always reports `changed`. Fix with `changed_when: false` for tasks that never change state, or `changed_when: some_condition` based on the registered result.

6. **What does `--syntax-check` verify?**
   It checks that the playbook YAML is valid and that all referenced modules and variables are syntactically correct. It does not connect to any hosts and does not validate that modules exist in installed collections.

7. **What does `gather_facts: false` do and when would you use it?**
   It skips the implicit `setup` module call at the start of a play, which normally collects system facts. Use it when you don't need facts and want to speed up the play (shaves a few seconds per host).

8. **What command-line flag runs the playbook interactively, one task at a time?**
   `--step` — Ansible asks before each task whether to run it (`y`), skip it (`n`), or continue automatically (`c`).
