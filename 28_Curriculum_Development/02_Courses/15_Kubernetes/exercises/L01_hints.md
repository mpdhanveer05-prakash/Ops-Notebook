# C15-L01 assignment hints

Open one hint at a time, after a real attempt.

<details>
<summary>Hint 1: the cluster config</summary>

Start from the lab's `kind-config.yaml`. You need one `control-plane` entry and three `worker` entries, a top-level `name`, and the `image` line on every node. Use a NodePort between 30000 and 32767 and make the same number the `containerPort` in `extraPortMappings`; the `hostPort` must be free on your machine.
</details>

<details>
<summary>Hint 2: a patch you can prove</summary>

A `KubeletConfiguration` patch with `maxPods` changes `status.capacity.pods` on every node. Prove it with `kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.status.capacity.pods}{"\n"}{end}'`. Remember the `apiVersion: kubelet.config.k8s.io/v1beta1` line inside the patch.
</details>

<details>
<summary>Hint 3: the manifest</summary>

Generate the Deployment with `kubectl create deployment web --image=nginx:1.30.6-alpine --replicas=4 --dry-run=client -o yaml > web.yaml`, then add the readiness probe (`httpGet` on `/` port 80) and append a Service with `type: NodePort` and the same selector as the pod labels. Check that the Service selector matches the pod template labels, not the Deployment's own labels.
</details>

<details>
<summary>Hint 4: measuring the experiments</summary>

Run `date` before and after, or watch with `kubectl get pods -w`. Time starts when the object disappears or the node stops, and ends when `kubectl get deploy web` shows `4/4` again. For the node experiment add the short `tolerationSeconds` toleration from the lab, or accept a five-minute wait and record it.
</details>

<details>
<summary>Hint 5: the note</summary>

Name the component for each problem: placement (kube-scheduler), self-healing (controllers such as the ReplicaSet and node controllers), rolling updates (the Deployment controller), discovery (Services, covered in C15-L09). Quote the supported minors from the release page and write the date you looked at it.
</details>
