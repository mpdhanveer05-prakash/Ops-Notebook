# L08 Knowledge Check — Hints

1. One error means Ansible could not even start the connection. The other means the connection worked but something went wrong once the module ran. Which is which?

2. Each additional `v` in `-v`, `-vv`, `-vvv`, `-vvvv` shows more detail. Which level reveals the SSH command line?

3. `register: result` captures the task result dict. What key contains the shell exit code?

4. Shell modules always report `changed` because Ansible cannot know if the command made a change. What YAML key lets you explicitly declare when a task should be counted as changed?

5. A handler runs only if notified by a task that reported `changed`. If the task already found the state correct, it reports `ok`. What does that mean for the handler?

6. The `debugger:` key on a task opens an interactive shell under a specific condition. What does `on_failed` trigger?

7. You want to know which task is taking the longest. There's a callback plugin for that. What is it called?

8. SSH refuses connection with "Host key verification failed." You need to remove the old key. What `ssh-keygen` flag removes a key by hostname or IP?
