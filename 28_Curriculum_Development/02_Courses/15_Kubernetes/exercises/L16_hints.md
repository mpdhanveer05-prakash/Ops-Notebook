# C15-L16 Brewbase in three environments: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: starting the base</summary>

Split `plain/brewbase.yaml` into one file per service (Deployment plus Service), list them in `base/kustomization.yaml`, and replace the hand-written ConfigMap with a `configMapGenerator`. Render with `kubectl kustomize kustomize/base` and check that the Deployments reference the hashed ConfigMap name.
</details>

<details>
<summary>Hint 2: overlays render but the namespace is missing</summary>

`namespace:` does not create the namespace. Run `kubectl create namespace brewbase-dev` (and prod) before `kubectl apply -k`.
</details>

<details>
<summary>Hint 3: the replicas or image did not change</summary>

`replicas` matches by the Deployment **name** (`orders-api`), and `images` matches by the image **name** without the tag (`hashicorp/http-echo`). Render the overlay and grep for `replicas:` and `image:`.
</details>

<details>
<summary>Hint 4: patch errors</summary>

For the resources patch use a strategic merge patch with the Deployment name and the container name (`api`). For the argument change use a JSON 6902 patch with a `target` and the path `/spec/template/spec/containers/0/args/1`. If the target is not found, compare the name with the rendered base.
</details>

<details>
<summary>Hint 5: the component</summary>

A component file has `kind: Component` and `apiVersion: kustomize.config.k8s.io/v1alpha1`. The overlay lists it under `components:` (not `resources:`).
</details>

<details>
<summary>Hint 6: kubectl diff -k is not empty after apply</summary>

Read the diff. If it shows a new ConfigMap name, you changed the overlay after applying; apply again. If it shows fields you never set, something mutates the object; note which.
</details>
