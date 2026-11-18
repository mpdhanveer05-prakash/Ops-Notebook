# C15-L19 assignment hints

Open one hint at a time, after a real attempt.

<details>
<summary>Hint 1: introducing the unknown key to trigger silent failure</summary>

Edit `values.yaml` and add a top-level key with a typo, for example `database.hots: db-service`. Run `helm upgrade` without a schema. Observe that Helm exits 0 and the application silently uses the old value. Add `values.schema.json` with `"additionalProperties": false` at the top level and repeat: Helm should now exit non-zero with a schema validation error listing the unknown key.
</details>

<details>
<summary>Hint 2: creating a schema that marks the key invalid</summary>

In `values.schema.json`, add:

```json
{
  "$schema": "https://json-schema.org/draft-07/schema#",
  "type": "object",
  "additionalProperties": false,
  "properties": {
    "database": {
      "type": "object",
      "properties": {
        "host": { "type": "string" }
      },
      "additionalProperties": false
    }
  }
}
```

Run `helm lint -f values-bad.yaml` to confirm rejection. Record the exact error message.
</details>

<details>
<summary>Hint 3: staging a failing pre-upgrade hook Job</summary>

Add a Job to `templates/hooks/fail-hook.yaml` with annotation `"helm.sh/hook": pre-upgrade` and a container command of `sh -c "exit 1"`. Run `helm upgrade`. Observe the release state with `helm history`. Retrieve the Job logs with `kubectl logs -n <ns> -l helm.sh/chart=brewbase -l helm.sh/hook=pre-upgrade`. To fix: change the command to `sh -c "echo migration complete; exit 0"`, roll back the failed release, then upgrade again.
</details>

<details>
<summary>Hint 4: recording helm history before and after</summary>

Before each experiment: `helm history <release> -n <namespace>`. After the fix and re-upgrade: run it again. Each revision shows its status (`deployed`, `failed`, `superseded`). Include the full table in your documentation. The revision numbers increment on every install and upgrade attempt, so a failed upgrade still creates a revision.
</details>
