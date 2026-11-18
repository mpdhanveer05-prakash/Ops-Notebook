# C15-L32 Practical assignment: hints

<details>
<summary>Hint 1: tier and opening hours in the types</summary>

Add `Tier string` with `// +kubebuilder:validation:Enum=standard;premium` and `// +kubebuilder:default=standard`, and `OpeningHours string` with `// +kubebuilder:validation:Pattern=...` and `// +optional`. In the hand-written CRD the equivalents are `enum:` and `default:` under the property.
</details>

<details>
<summary>Hint 2: the three CEL rules</summary>

Put them on the spec type as `XValidation` markers (or under `x-kubernetes-validations`). Immutability: `rule="self.tier == oldSelf.tier"`. Replica cap: `rule="self.tier == 'premium' || self.replicas <= 3"`. Hours for premium: `rule="self.tier != 'premium' || has(self.openingHours)"`. A defaulted `tier` is present at validation time, but old objects created before the field existed may lack it; think about `has(self.tier)`.
</details>

<details>
<summary>Hint 3: the controller changes</summary>

In the Deployment mutate function set `dep.Labels["brewbase.example.com/tier"] = shop.Spec.Tier` (and on the pod template if you want it on Pods). For the ConfigMap, copy `shop.Spec.Menu` into a new map and, when `OpeningHours != ""`, add `data["hours.txt"] = shop.Spec.OpeningHours`. Do not mutate the shop's own map.
</details>

<details>
<summary>Hint 4: observedGeneration</summary>

Add `ObservedGeneration int64 `json:"observedGeneration,omitempty"`` to the status and set it to `shop.Generation` in the status update. Include it in the "changed?" comparison so the update happens when only the generation changed. Add a printcolumn for Tier: `+kubebuilder:printcolumn:name="Tier",type=string,JSONPath=`.spec.tier``.
</details>

<details>
<summary>Hint 5: evaluating an operator</summary>

Use the repository's releases page for maintenance and Kubernetes version support, the docs' upgrade page, the Helm chart or install manifests for the RBAC, and the documentation about backups and deletion. Quote the link next to each answer.
</details>
