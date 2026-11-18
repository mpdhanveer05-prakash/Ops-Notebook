# C15-L27 A systematic method for failing workloads: assignment and lab hints

Graded hints for the lab (LAB27). Self-score 10 points per scenario; level 1 costs 2 points, level 2 costs 4, level 3 costs 6. Open one hint at a time, only after a real attempt.

<details>
<summary>Level 1 hints (the first place to look, minus 2 points each)</summary>

- S1: the Pod restarts. Which command shows the last output of a container that already died?
- S2: the status contains "Image". What does the Failed event say?
- S3: the Pod never starts and has no logs. What does `describe` say under Events?
- S4: look at `Last State` in `describe`, and at the Pod's limits.
- S5: the Pod has no node. Which event comes from the scheduler?
- S6: the Pod has a deletion timestamp but remains. Look at its metadata.
- S7: `ContainerCreating` for minutes. What do the Events say about volumes?
- S8: Pods are Running and Ready, but nobody can reach the Service. Compare the Service with the Pod labels.
</details>

<details>
<summary>Level 2 hints (the class of cause, minus 4 points each)</summary>

- S1: a required setting is absent from the environment.
- S2: the tag in the manifest does not exist.
- S3: an object exists, but a key inside it does not match what the Pod references.
- S4: the container uses more memory than the limit allows.
- S5: a placement constraint cannot be met by any node.
- S6: something is blocking final removal of the object.
- S7: the Pod mounts an object that has not been created.
- S8: a label selector and the labels do not agree (see `kubectl get endpointslices`).
</details>

<details>
<summary>Level 3 hints (the fix, minus 6 points each)</summary>

- S1: `kubectl -n lab27 set env deploy/s1 DB_HOST=...`.
- S2: set the image back to an existing tag (`kubectl set image`).
- S3: point the `secretKeyRef` at the key that exists in `s3-secret` (`kubectl get secret s3-secret -o jsonpath='{.data}'`).
- S4: raise the memory limit (measure first; 128Mi is enough here).
- S5: remove the impossible `nodeSelector` (or label a node on purpose).
- S6: remove the finalizer with a merge patch once you know nothing needs its clean-up.
- S7: create the ConfigMap the Pod mounts.
- S8: change the Service selector to match the Pod labels.
</details>
