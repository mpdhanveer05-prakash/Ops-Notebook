# C15-L29 Practical assignment: reference solution and marking notes

## Reference solution

`apps/brewbase/overlays/production/kustomization.yaml`:

```yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
  - ../../base
  - presync-job.yaml
  - postsync-job.yaml
replicas:
  - name: web
    count: 3
labels:
  - pairs:
      environment: production
```

`presync-job.yaml` (the PostSync one is identical with `PostSync`, name `smoke` and the message `production smoke passed`):

```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: preflight
  annotations:
    argocd.argoproj.io/hook: PreSync
    argocd.argoproj.io/hook-delete-policy: HookSucceeded
spec:
  backoffLimit: 0
  template:
    spec:
      restartPolicy: Never
      containers:
        - name: preflight
          image: busybox:1.37
          command: ["sh", "-c", "echo running pre-flight checks"]
```

`bootstrap/brewbase-prod.yaml`:

```yaml
apiVersion: argoproj.io/v1alpha1
kind: AppProject
metadata:
  name: brewbase-prod
  namespace: argocd
spec:
  sourceRepos:
    - http://gitserver.gitops.svc.cluster.local:8080/fleet.git
  destinations:
    - server: https://kubernetes.default.svc
      namespace: brewbase-production
  clusterResourceWhitelist: []
  roles:
    - name: viewer
      policies:
        - p, proj:brewbase-prod:viewer, applications, get, brewbase-prod/*, allow
---
apiVersion: argoproj.io/v1alpha1
kind: ApplicationSet
metadata:
  name: brewbase-production
  namespace: argocd
spec:
  syncPolicy:
    preserveResourcesOnDeletion: true
  generators:
    - list:
        elements:
          - env: production
  template:
    metadata:
      name: "brewbase-{{env}}"
    spec:
      project: brewbase-prod
      source:
        repoURL: http://gitserver.gitops.svc.cluster.local:8080/fleet.git
        targetRevision: HEAD
        path: "apps/brewbase/overlays/{{env}}"
      destination:
        server: https://kubernetes.default.svc
        namespace: "brewbase-{{env}}"
      syncPolicy:
        automated:
          selfHeal: true
        syncOptions:
          - CreateNamespace=true
```

Notes: the AppProject must exist before the Application that uses it. Because both live in `bootstrap/`, the root Application creates them in one sync, and Argo CD retries the Application until the project exists; to be strict, give the project `argocd.argoproj.io/sync-wave: "-1"`. The destination namespace `brewbase-production` is created by `CreateNamespace=true`. Project namespace matching uses glob patterns, so a literal name is the strictest choice.

Project enforcement test: a `ClusterRole` in the production path produces a condition similar to "resource rbac.authorization.k8s.io:ClusterRole is not permitted in project brewbase-prod" (the exact wording differs by version; capture your own).

## Change note (example)

Production syncs automatically and self-heals, but does not prune: a manifest removed from Git leaves the live object in place, so a bad merge cannot delete a Service or PersistentVolumeClaim. To remove an object on purpose: delete the manifest in a reviewed pull request, merge, then run a one-off sync with prune limited to that resource (or delete the live object), and record both steps in the change ticket.

## Marking notes

- **Core (must):** production Application exists, in project `brewbase-prod`, 3 ready replicas, no `prune` in its policy; everything came from Git; the project refusal was demonstrated.
- **Quality:** hooks have delete policies; the ApplicationSet uses `preserveResourcesOnDeletion`; the change note gives a concrete safe deletion procedure rather than "be careful".
- **Common errors:** putting `prune: false` in the wrong place (it belongs under `automated`); referencing the project by a name that does not exist; forgetting that hooks inherit the overlay's namespace; applying the ClusterRole by `kubectl` instead of through Git.
- **Stretch credit:** `ignoreDifferences` for replicas plus an HPA; a `git` directories generator replacing the list.
