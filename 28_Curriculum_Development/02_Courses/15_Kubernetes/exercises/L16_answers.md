# C15-L16 Kustomize - bases, overlays and components: knowledge check answers

1. It loads the kustomization's resources, generates ConfigMaps and Secrets, applies patches and transformers and prints the final multi-document YAML to standard output. It does **not** contact the cluster or apply anything (`kubectl apply -k` does that).

2. You can apply, test and lint the base directly, every overlay stays small (only differences), and a reader can understand the application without knowing Kustomize. It is also the reference for "what is common to all environments".

3. The cluster name is `brewbase-config-<hash>` (a content hash suffix). Changing a literal changes the hash, so the name changes; Kustomize rewrites the Deployment's `configMapRef` to the new name, which changes the pod template and triggers a rolling update. (A hand-written ConfigMap would change in place and running pods would not restart.)

4. ```yaml
   replicas:
     - name: orders-api
       count: 3
   images:
     - name: hashicorp/http-echo
       newTag: "1.0"
   ```

5. Choose JSON 6902 to edit a specific list index, remove a list entry, or change something strategic merge cannot express (a CRD without merge keys). Its main risk is positional paths: if the list order changes in the base, the patch silently alters or fails on the wrong element.

6. `commonLabels` also adds the labels to `spec.selector`, which is immutable on existing Deployments, so `kubectl apply` fails (and pods would no longer match). The safe alternative is the `labels` field with `includeSelectors: false`.

7. The component adds a PodDisruptionBudget (`kind: PodDisruptionBudget`). Prove it with `diff <(kubectl kustomize overlays/dev) <(kubectl kustomize overlays/prod)` or `kubectl kustomize overlays/prod | grep -c 'kind: PodDisruptionBudget'` versus the same for dev.

8. 0: no differences; 1: differences found; >1 (such as 2): the command failed (error). In a pipeline: treat 0 after apply as success, 1 as "review needed" before apply, and anything greater as a pipeline failure.

9. Examples: a controller or admission webhook mutates the objects after creation (injecting fields), the apply did not complete or an object was skipped, a field defaulted by the API server renders differently, the cluster object was edited by hand since, a generated ConfigMap name differs because the overlay changed after the apply, or the diff targets a different namespace/context. Inspect the diff lines to decide.

10. Helm: distribute versioned packages (charts) through registries; need real templating, conditionals and dependencies; release history and rollback; consuming third-party software. Kustomize: base stays valid YAML and easy to read; no template language; ideal for last-mile overlays on your own services and for patching a rendered third-party chart. Together: render or install a chart with Helm, then apply a Kustomize overlay on the output (or use both in Argo CD or Flux).

11. `namespace:` only sets `metadata.namespace` on the resources in the kustomization. A Namespace is its own object: create it with `kubectl create namespace` or include a Namespace manifest in a resource.
