# L06 Knowledge Check — Hints

1. One outputs a value. The other controls flow (loops, conditionals). Which delimiter is which?

2. The `validate` parameter runs a command before the file is deployed. What does `%s` represent in the validate command? What happens if the command fails?

3. `default()` is a Jinja2 filter. It takes one argument. What does it return when the variable it is applied to is not defined?

4. `ansible_managed` is a special variable Ansible provides. It is typically put in a comment at the top of a template. What information does it contain?

5. Jinja2 `for` loops use `{% for x in list %}`. How do you end the loop?

6. By default, `{% %}` tags leave whitespace in the output. What character inside the tag strips trailing whitespace?

7. YAML treats `{` as the start of a mapping. What happens when Ansible tries to parse `dest: {{ path }}`? How do you fix it?

8. ansible-core 2.19 made conditionals stricter. What must the `when:` expression evaluate to? What filter converts a string to that type?
