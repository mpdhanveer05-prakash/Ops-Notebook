# C15-L29 Practical assignment: hints

Try the task for a while before opening each hint.

<details>
<summary>Hint 1: the overlay and the repository</summary>

Copy `apps/brewbase/overlays/staging` to `production`, change `count` to 3 and the label pair to `environment: production`. Render it locally first: `kubectl kustomize apps/brewbase/overlays/production`. Commit and push before looking at Argo CD.
</details>

<details>
<summary>Hint 2: the project</summary>

An AppProject needs `sourceRepos` (the in-cluster URL of the `fleet` repository), `destinations` (server `https://kubernetes.default.svc`, namespace `brewbase-production`), and `clusterResourceWhitelist: []` to forbid cluster-scoped kinds. A role looks like `p, proj:brewbase-prod:viewer, applications, get, brewbase-prod/*, allow`. Put the AppProject manifest under `bootstrap/` so the root Application creates it, or apply it once and mention that in your note.
</details>

<details>
<summary>Hint 3: the ApplicationSet</summary>

Either add `- env: production` to the list generator and change `project` to a template parameter, or write a second ApplicationSet. If you add a field to every list element (for example `project: default`), reference it as `{{project}}`. `prune: true` must be absent (not `false`) or set to `false`. For deletion safety use `spec.syncPolicy.preserveResourcesOnDeletion: true` on the ApplicationSet and no resources finalizer in the template.
</details>

<details>
<summary>Hint 4: hooks</summary>

Hooks are plain Jobs with annotations `argocd.argoproj.io/hook: PreSync` (or `PostSync`) and `argocd.argoproj.io/hook-delete-policy: HookSucceeded`. Give each a unique name and a `restartPolicy: Never`. Remember the namespace: put the hook in the overlay so Kustomize places it in the same namespace.
</details>

<details>
<summary>Hint 5: proving the project is enforced</summary>

Add a minimal `ClusterRole` (any rule) to the production overlay's `resources`, push, hard-refresh the Application, then read `kubectl -n argocd get application brewbase-production -o jsonpath='{.status.conditions}'`. The message mentions that the resource is not permitted in the project. Remove the file and push again.
</details>

<details>
<summary>Hint 6: the change note</summary>

A safe deletion in a no-prune environment: delete the manifest in a reviewed pull request, then either delete the live object by hand after merge, or run a one-off sync with prune for that Application and resource, and confirm it in the audit trail.
</details>
