# L03 Knowledge Check — Hints

1. The flag `-b` stands for "become." What does Ansible become on the remote host when it runs with this flag?

2. The `command` module runs a command without a shell. What shell features does it therefore not support? When you need those features, which module do you use?

3. A FQCN has three parts separated by dots: namespace, collection, and module name. Why is `ansible.builtin.copy` clearer than just `copy`?

4. Two flags together give you a safe preview. One prevents any changes. The other shows file diffs. What are they?

5. Ubuntu uses `apt`. Rocky Linux uses `dnf`. What module works on both without you needing to know which package manager is installed?

6. `ansible-doc` has a `-s` flag for a short view. What information does the short view leave out compared to the full view?

7. Ansible reports three possible success statuses per task. Green means no change. Yellow means a change was made. What colour and word indicate a change?

8. `ansible-doc` lists modules. What argument or flag do you add to restrict the listing to only the `ansible.builtin` collection?
