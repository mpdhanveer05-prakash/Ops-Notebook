# C15-L22 NetworkPolicy and protecting Secrets: knowledge check answers

1. **(b) All ingress is denied, egress is unaffected.** The policy selects every Pod (empty selector) and lists only `Ingress` in `policyTypes`, with no allow rules. Egress stays open because no policy isolates the Pods for egress.

2. DNS egress is missing: the lookup is traffic to CoreDNS and is dropped. The fix is a NetworkPolicy (`policyTypes: [Egress]`, `podSelector: {}`) allowing egress to Pods labelled `k8s-app: kube-dns` in the namespace labelled `kubernetes.io/metadata.name: kube-system`, on UDP 53 and TCP 53 (selectors in one `to` item).

3. (i) is **AND**: only Pods that match the pod labels **and** live in a matching namespace. (ii) is **OR**: all Pods in matching namespaces plus Pods with the labels in the policy's own namespace. (ii) is wider. The only visible difference is the extra hyphen.

4. The union: both `app=a` and `app=b` are allowed. No policy can block what another allows because NetworkPolicy has only allow rules and no priority; to block `app=a`, remove the first policy's rule (or stop it selecting the Pod).

5. Enforcement is done by the CNI plugin, not by the API server. If the plugin does not implement NetworkPolicy, the objects are stored and ignored. Prove enforcement with a deny test: start a Pod that should be blocked and show that the connection times out (for example `curl -m 3` returns exit code 28 or status `000`), and that adding the allow rule makes it succeed.

6. Base64 is a reversible encoding, so anyone who can read the Secret or the etcd bytes can recover it. Encryption at rest makes the API server encrypt the value before writing it to etcd, with a key etcd does not hold. The first provider in the list encrypts all new writes; later providers are used only to decrypt objects stored with their prefix. `identity` first means no encryption.

7. Order: (1) add the new key as the second provider on every API server and restart them; (2) move the new key to first and restart; (3) re-encrypt all existing Secrets by rewriting them (`kubectl get secrets -A -o json | kubectl replace -f -`); (4) remove the old key and restart. `identity: {}` is kept last so the API server can still read objects stored in plain text until they have been rewritten; if it were removed too early, reads of old data would fail.

8. Sealed Secrets: a cluster controller decrypts a `SealedSecret` that you encrypted with its public key, so the file is safe to commit (bound to one cluster key). SOPS with age: encrypts the values inside YAML files with a key you control so Git holds ciphertext and the GitOps tool decrypts at deploy time. External Secrets Operator: syncs values from an external secret manager into Secrets so Git holds only references. Choose ESO when a company secret manager (Vault, a cloud service) is already the source of truth with central rotation and audit, as for the API key that rotates monthly.

9. Confirm with `kubectl auth can-i get configmaps/brewbase-config -n brewbase --as system:serviceaccount:brewbase:worker` (answer `no`). Add one `get` rule on `configmaps` with the right `resourceNames` (or the right name) to the worker's Role. You may not have seen the error earlier because under default deny the request never reached the API server (timeout): network problems hide RBAC problems until the network is fixed.
