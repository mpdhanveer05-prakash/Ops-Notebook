# L06 Knowledge Check — Answers

1. **What is the difference between `{{ }}` and `{% %}` in Jinja2?**
   `{{ expression }}` outputs the value of an expression (variable, filter result, etc.). `{% statement %}` executes a control flow statement (for, if, set, block) without directly outputting text.

2. **What does the `validate` parameter in the `template` module do?**
   It runs a command on a temporary copy of the rendered file before replacing the live file. If the command exits non-zero, the deployment is aborted and the live file is not touched. `%s` in the command is replaced with the temp file path.

3. **What does `{{ port | default(8080) }}` return if `port` is not defined?**
   `8080` — the `default` filter returns its argument when the variable is undefined or empty.

4. **What does `ansible_managed` contain?**
   A string identifying that the file is managed by Ansible, including the template source path, the control node hostname, and the timestamp. Example: `Ansible managed: /path/to/template on 2026-11-18 by ubuntu`.

5. **How do you iterate over a list in a Jinja2 template?**
   ```
   {% for item in my_list %}
   {{ item }}
   {% endfor %}
   ```

6. **What does `-%}` do at the end of a block tag?**
   The `-` before `%}` strips the trailing whitespace and newline after the tag. Without it, each `{% %}` tag produces a blank line in the output.

7. **Why must YAML values containing Jinja2 expressions be quoted?**
   YAML parses `{` as the start of a mapping. A value like `dest: {{ path }}` is a YAML syntax error. Quoting it — `dest: "{{ path }}"` — tells the YAML parser to treat the whole value as a string.

8. **What ansible-core 2.19+ change affects conditional expressions?**
   Conditionals (`when:`) must evaluate to a strict boolean. Passing an untrusted string or a non-boolean expression raises `The conditional result was not boolean`. Use the `| bool` filter to convert strings to booleans: `when: some_var | bool`.
