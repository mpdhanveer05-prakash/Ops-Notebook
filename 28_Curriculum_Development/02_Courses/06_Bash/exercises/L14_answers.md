# C06-L14 Knowledge check: answers

1. **d) `{"id": 1, "tags": []}`.** (a) uses single quotes; (b) has a trailing comma; (c) has a leading zero, which JSON numbers forbid. An empty array is fine.

2. ```yaml
   service:
     name: orders-api
     replicas: 3
     ports:
       - "8080:8080"
       - "9090:9090"
   ```
   The port mappings are quoted: they contain `:` and, unquoted, a YAML 1.1 loader could read digits-colon-digits as a base-60 number.

3. A YAML 1.1 loader (PyYAML) gives `enabled: False`, `country: False`, `python: 3.1` (a float) and `mode: 420` (octal 0644). Write:
   ```yaml
   enabled: false          # a real boolean: use true/false, never on/off
   country: "NO"
   python: "3.10"
   mode: "0644"
   ```

4. `|` (literal) keeps every newline and ends with one newline; `>` (folded) joins lines with spaces, keeping one final newline; `|-` keeps newlines but strips the final one. A shell script must keep its lines, so use `|` (a trailing newline is harmless and conventional for scripts).

5. **An indentation mismatch around line 14:** a key indented differently from its siblings (often one space too deep, as in `image:` under a list item), or a plain value containing `: `. Look at line 14 and the lines just above it - the parser reports where it noticed the problem, usually the first line that no longer fits. Compare the column of the reported key (16) with the column of the sibling keys.

6. **Valid JSON is (almost) valid YAML 1.2,** because YAML's flow style uses the same braces, brackets and double-quoted strings - so a YAML loader reads JSON. The reverse does not hold: block-style YAML (indentation, `- ` items, unquoted strings, comments, anchors) is not JSON, so `jq` rejects it. (`yq -o json` converts YAML for jq, C06-L16.)

7. yamllint checks syntax and style, not meaning: `country: NO` or `python: 3.10` are perfectly valid YAML but load as `false` and `3.1`. Catch it in CI by loading the file and asserting values (a small test, `jq -e` after conversion), using a schema or the target tool's own validation (`docker compose config`, `kubectl apply --dry-run=server`), and by enabling yamllint's `truthy` rule.

8. **JSON has no comments,** so `jq`, the application's JSON parser and any API that reads the file fail with a parse error at that line. Suggest putting the note in the commit message, an issue, a README next to the file, or a dedicated field such as `"_comment": "TODO raise limit"` if the consumer ignores unknown keys - or switching to a format that supports comments if the tool allows it.
