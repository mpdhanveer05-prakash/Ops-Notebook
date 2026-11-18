# C15-L32 Practical assignment: reference solution and marking notes

## Reference solution (types and rules)

```go
// +kubebuilder:validation:XValidation:rule="self.tier == oldSelf.tier",message="tier is immutable"
// +kubebuilder:validation:XValidation:rule="self.tier == 'premium' || self.replicas <= 3",message="standard shops may have at most 3 replicas"
// +kubebuilder:validation:XValidation:rule="self.tier != 'premium' || has(self.openingHours)",message="premium shops must set openingHours"
type BrewbaseShopSpec struct {
	// ... existing fields ...
	// +kubebuilder:validation:Enum=standard;premium
	// +kubebuilder:default=standard
	Tier string `json:"tier"`
	// +kubebuilder:validation:Pattern=`^[0-2][0-9]:[0-9]{2}-[0-2][0-9]:[0-9]{2}$`
	// +optional
	OpeningHours string `json:"openingHours,omitempty"`
}
```

Controller changes: in the ConfigMap mutate, `data := map[string]string{}; for k, v := range shop.Spec.Menu { data[k] = v }; if shop.Spec.OpeningHours != "" { data["hours.txt"] = shop.Spec.OpeningHours }; cm.Data = data`; in the Deployment mutate, `dep.Labels = merge(labels, map[string]string{"brewbase.example.com/tier": shop.Spec.Tier})`; in the status block set `shop.Status.ObservedGeneration = shop.Generation` and include it in the comparison.

Demonstration commands:

```bash
kubectl apply -f premium.yaml                         # accepted
kubectl patch bshop oak-street --type merge -p '{"spec":{"tier":"premium"}}'   # rejected: tier is immutable
kubectl apply -f standard-four.yaml                   # rejected: standard shops may have at most 3 replicas
kubectl get deploy oak-street -L brewbase.example.com/tier
kubectl get configmap oak-street-menu -o jsonpath='{.data.hours\.txt}'
kubectl get bshop oak-street -o jsonpath='{.status.observedGeneration} {.metadata.generation}{"\n"}'
```

## Marking notes

- **Core:** rules reject with the authored messages; immutability uses `oldSelf`; the tier label, `hours.txt` and `observedGeneration` work; the Tier column appears.
- **Quality:** the candidate bounded strings so CEL cost stays small; copied the menu map instead of mutating spec; discussed existing objects without `tier` (a default fills it only on create or when read through the new schema).
- **Evaluation:** five checklist answers each with a source link (maintainers and release cadence, supported Kubernetes versions, CRD maturity, upgrade steps, RBAC, deletion behaviour); unsupported claims are marked down.
- **Common errors:** forgetting `make generate manifests` before `make install`; writing status with `Update` instead of `Status().Update`; adding the immutable rule with the wrong scope so it runs on create and fails; using `has()` on a defaulted field and thereby never enforcing the rule.
- **No-Go path:** full marks for items 1, 2 and the rejection demonstrations plus clear pseudo-code for the controller.
