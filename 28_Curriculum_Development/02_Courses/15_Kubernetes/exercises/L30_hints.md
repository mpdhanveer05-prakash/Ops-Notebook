# C15-L30 Practical assignment: hints

<details>
<summary>Hint 1: the production Kustomization</summary>

Copy the `apps-staging` block in `clusters/lab/apps.yaml`, rename it, change `path` to `./apps/production` and `dependsOn` to `apps-staging`. Create `apps/production/release.yaml` with a Namespace `production` and a HelmRelease `web` that mirrors staging. The chart schema requires an integer `replicaCount`.
</details>

<details>
<summary>Hint 2: two recipients</summary>

Generate a second key with `age-keygen -o second.agekey`. SOPS accepts a comma-separated list: `--age "$PUB1,$PUB2"`. After encrypting, count the recipients: `grep -c 'recipient:' apps/production/payments-key.enc.yaml`. To prove each key alone works, set `SOPS_AGE_KEY_FILE=age.agekey` and decrypt, then repeat with `second.agekey`. Only the key in `sops-age` matters for the cluster, so add both to that Secret, or keep the second one as an operator key.
</details>

<details>
<summary>Hint 3: the promotion</summary>

Branch, edit one line (`tag:`), commit with a message that names the version, merge to `main` and push. Then `flux reconcile source git flux-system` and `flux get helmreleases -A`. `git log --oneline -- apps/production` shows the change history for the folder.
</details>

<details>
<summary>Hint 4: the extra fault</summary>

Pick something reproducible: change `sourceRef.name` to `flux-sytem`, or add a `dependsOn` on a name that does not exist. Use `flux get kustomizations`, then `flux logs --kind=Kustomization --name=apps-production --since=5m`. Record the exact message before you fix it.
</details>

<details>
<summary>Hint 5: the recommendation</summary>

Use the comparison table rows: UI, tenancy model, Helm handling, multi-cluster shape, image automation, ordering. A team description helps (size, number of clusters, who needs to see deployments). End with the single biggest risk of your choice and how you would reduce it.
</details>
