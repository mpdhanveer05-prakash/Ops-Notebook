# L04 Knowledge Check — Hints

1. A handler is a special kind of task. Think about when it is NOT run versus when it IS run. What condition must be true for a handler to execute?

2. Both tasks and handlers call modules. What is the key difference in when each one runs during a play?

3. The `notify` keyword appears in a task. What does it connect the task to? Under what condition does the connection matter?

4. Tags label individual tasks. What command-line flag tells `ansible-playbook` to run only tasks with a specific tag?

5. The `shell` module runs arbitrary commands. Ansible cannot inspect the command's side effects. What YAML key lets you tell Ansible explicitly when the task should be counted as changed?

6. `--syntax-check` runs before connecting to any host. What does it check? What does it NOT check?

7. At the start of each play, Ansible collects facts from each host. What directive disables this? Why might you want to disable it?

8. Sometimes you want to review and approve each task before it runs. What flag turns a playbook run into an interactive step-through?
