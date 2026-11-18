# L06 Knowledge Check — Solution

**Q1:** `{{ }}` = output expression. `{% %}` = control flow statement (for, if, set). No text output from `{% %}`.

**Q2:** `validate: nginx -t -c %s` — `%s` is the temp file path. If `nginx -t` exits non-zero, deployment is aborted. Live file stays unchanged.

**Q3:** `8080` — `default(value)` returns the argument when the left-hand variable is undefined or empty string.

**Q4:** A string like: `Ansible managed: /path/template.j2, by user on host, 2026-11-18`. Put it in a comment at the top of the managed file.

**Q5:** `{% for item in list %}` ... `{% endfor %}`

**Q6:** `-%}` strips trailing whitespace/newline. `{%-` strips leading whitespace.

**Q7:** YAML syntax error — `{` starts a mapping. Fix: `dest: "{{ path }}"` (quote the entire value).

**Q8:** Must evaluate to a boolean. Use `| bool` filter: `when: some_string_var | bool`.
