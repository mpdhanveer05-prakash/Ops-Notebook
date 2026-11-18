# C15-L17 Using Helm 4: knowledge check answers

1. A chart is the package (templates, default values, metadata). A release is one named installation of a chart in a namespace. A revision is a numbered version of a release. One install, two upgrades and one rollback gives **1 release with 4 revisions** (install = 1, upgrades = 2 and 3, rollback = 4, whose content equals an earlier revision).

2. As Secrets in the release's namespace, named `sh.helm.release.v1.<release>.v<revision>` (type `helm.sh/release.v1`). If they are deleted, Helm no longer knows the release (`helm list` omits it, history and rollback are gone) while the Kubernetes objects keep running, so a later `helm install` can conflict with objects it did not create.

3. (a) `-f b.yaml -f a.yaml`: **2** (the later file wins). (b) **5**: all files are merged first (b wins over a, giving 3) and then `--set` is applied on top.

4. YAML typing: `1.10` becomes the number 1.1, so the tag renders as `1.1`. Use `--set-string image.tag=1.10` (or quote it in a values file).

5. `[--c]`. Lists are replaced as a whole, not merged, so the defaults are lost; to keep them you must supply `[--a, --b, --c]`.

6. Back to the chart default (1 replica unless the chart says otherwise): Helm does not remember earlier `--set` flags on upgrade unless you use `--reuse-values`. Robust fix: keep all overrides in values files in Git and pass every file on every `helm upgrade --install`.

7. OCI: `helm install eg oci://docker.io/envoyproxy/gateway-helm --version v1.10.0 -n envoy-gateway-system --create-namespace`. Classic: `helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/`, `helm repo update`, `helm install metrics-server metrics-server/metrics-server --version 3.14.0`. Difference: OCI has no `repo add` or `repo update`; the full address is used in the command and the version selects the tag (and digests can pin it).

8. Any four: who maintains it (publisher, official or verified); release cadence and last release date; images and where they come from (maintained, pinned); RBAC and privileges it installs (`helm template`); documentation and values schema; signatures or provenance and security report; licence; whether `appVersion` is current.

9. Three of: server-side apply by default for new installs; kstatus-based waiting; `--atomic` renamed `--rollback-on-failure` and `--force` renamed `--force-replace`; post-renderers are plugins; new plugin system (optional WebAssembly) and stable SDK; `registry login` takes a domain; install by digest; multi-document values files. Helm 3 security fixes end on **2027-02-10**.

10. Any two: data already written to a database; a schema migration that has already run (hooks' side effects); CRDs (Helm does not upgrade or delete them); objects Helm does not manage; external systems (DNS records, cloud resources) changed by other tools.

11. It removes Helm's record while leaving the deployed objects running, so Helm forgets the release: `helm list` no longer shows it, `uninstall` and rollback are impossible, and a later install of the same name collides with the leftovers. Use `helm uninstall` (or follow the recovery procedures of C15-L19).

12. The Bitnami catalogue changed in 2025 (DEP-27): versioned images moved to an unpatched legacy repository and the free tier is limited to hardened "latest" images, so a pinned chart pulls images that no longer get security fixes. Use the project's own images and chart or manifests, or an operator that provides maintained images.
