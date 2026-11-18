# C15-L18 assignment hints

Open one hint at a time, after a real attempt.

<details>
<summary>Hint 1: Chart.yaml and helpers</summary>

Start with `helm create brewbase` to generate the scaffold, then delete the default templates and rewrite them. In `Chart.yaml`, set `type: application`, `version: 0.1.0`, and `appVersion` to the current Brewbase image tag. Create `templates/_helpers.tpl` with at least two helpers: one for selector labels (name + instance only, no version) and one for common labels (selector labels + version + managed-by). Use `include` in all templates to reference helpers.
</details>

<details>
<summary>Hint 2: values.yaml structure</summary>

Group values by component. For example:

```yaml
services:
  ordersApi:
    image: brewbase/orders-api:1.0.0
    replicas: 2
    port: 3000
    resources:
      requests:
        cpu: 100m
        memory: 128Mi
postgres:
  storage: 10Gi
  storageClassName: standard
```

Document every key with a comment. The schema file will reference these paths exactly, so consistency matters.
</details>

<details>
<summary>Hint 3: values.schema.json</summary>

Generate a skeleton with `helm schema-gen values.yaml` (if installed) or write it by hand. At minimum, add `type` constraints for `replicas` (integer) and `port` (integer) and set `additionalProperties: false` at the top level to catch typos. Test rejection with `helm lint -f values-bad.yaml` where `values-bad.yaml` has a misspelt top-level key.
</details>

<details>
<summary>Hint 4: pre-install,pre-upgrade migration hook</summary>

Create a Job in `templates/hooks/migration-job.yaml` with annotation `"helm.sh/hook": pre-install,pre-upgrade` and `"helm.sh/hook-delete-policy": hook-succeeded`. The Job runs a database migration (or a no-op echo command for the lab). Make it idempotent: use `IF NOT EXISTS` in SQL or write a migration script that checks before acting.
</details>

<details>
<summary>Hint 5: publishing to the local OCI registry and installing two releases</summary>

Package with `helm package brewbase/` then `helm push brewbase-0.1.0.tgz oci://localhost:5001/charts --plain-http`. Install dev with `helm install brewbase-dev oci://localhost:5001/charts/brewbase --version 0.1.0 -f values-dev.yaml -n brewbase-dev --create-namespace --plain-http`. Install prod with the prod values file into `brewbase-prod`. Confirm both releases: `helm list -A`.
</details>
