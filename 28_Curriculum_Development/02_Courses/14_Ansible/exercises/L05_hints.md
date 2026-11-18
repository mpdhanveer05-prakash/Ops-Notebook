# L05 Knowledge Check — Hints

1. Think about the command-line flag `-e` or `--extra-vars`. If you can override any variable from the command line, what does that mean for its precedence?

2. Facts are collected automatically. What module does Ansible run at play start to collect them? (Hint: you can call it manually with `ansible all -m ...`)

3. Facts live in `ansible_facts`. The primary IPv4 address is under the `default_ipv4` key, and within that, under the `address` key. How do you access nested dict keys in Jinja2?

4. `register` saves something from a task. What does it save, and what can you do with it in later tasks?

5. You need to read a variable from `db-01` while running a task on `web-01`. Ansible has a magic variable that gives you access to every host's variables. What is it called?

6. `gather_subset` controls which categories of facts are collected. The `!` prefix means "not this one." What does `!all` do when combined with a category name?

7. The precedence ladder has extra vars at the top. If the same variable is defined in group_vars and also with `-e`, which one does Ansible use?

8. The `mandatory` filter is used in a Jinja2 expression. What happens if the variable it is applied to is not defined?
