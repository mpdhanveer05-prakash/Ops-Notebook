# L13 Knowledge Check — Answers

| Q | Answer | Explanation |
|---|---|---|
| 1 | **B** | `rest.InClusterConfig()` reads the token and CA cert mounted by Kubernetes at the well-known ServiceAccount path. |
| 2 | **B** | Informers reconnect automatically and maintain a local cache; a plain `Watch` exits when the connection drops. |
| 3 | **B** | `LabelSelector` applies key=value label filters server-side. `FieldSelector` filters on resource fields like `status.phase`. |
| 4 | **B** | `auth can-i` returning `no` means no Role or RoleBinding grants that verb+resource combination to that ServiceAccount. |
| 5 | **B** | `EndpointSlices` replaces the deprecated `Endpoints` API for new tool development. |
| 6 | **B** | Client-go uses semantic versioning aligned to Kubernetes: `v0.30.x` targets Kubernetes 1.30. |
| 7 | **B** | Phase `Running` only means the container process started. Readiness is tracked in `pod.Status.Conditions` via the `PodReady` condition type. |
| 8 | **B** | The dynamic client accepts any resource as `unstructured.Unstructured` without needing a generated typed struct. |
