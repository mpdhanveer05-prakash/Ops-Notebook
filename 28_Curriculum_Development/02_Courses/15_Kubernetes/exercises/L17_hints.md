# C15-L17 Install platform add-ons with Helm: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: predicting values</summary>

Maps are merged key by key. Files are merged in the order given, later files win. `--set` is applied after all files. Write the answer for each combination before running `helm template`.
</details>

<details>
<summary>Hint 2: finding the replicas line</summary>

`helm template ms metrics-server/metrics-server --version 3.14.0 -f a.yaml -f b.yaml | grep -n replicas`. The Deployment's `spec.replicas` is the line you want.
</details>

<details>
<summary>Hint 3: metrics-server never becomes ready on kind</summary>

kind kubelets use self-signed certificates. Add `args: [--kubelet-insecure-tls]` in a values file for this lab only, and read `kubectl -n kube-system logs deploy/metrics-server`.
</details>

<details>
<summary>Hint 4: the history looks wrong</summary>

Each `upgrade` and `rollback` creates a new revision. After install, upgrade and `rollback 1` you should see three revisions, the last described as a rollback to 1.
</details>

<details>
<summary>Hint 5: OCI install fails</summary>

There is no `repo add` for OCI: use the full `oci://...` address and `--version`. Check the exact version string (`v1.10.0`) and your network.
</details>

<details>
<summary>Hint 6: evaluating the RabbitMQ operator options</summary>

Look at the project's GitHub releases (what it publishes), the images the manifest uses, the RBAC it creates (`kubectl apply --dry-run=client -o yaml` or reading the manifest), and the date of the last release. State a decision and why.
</details>
