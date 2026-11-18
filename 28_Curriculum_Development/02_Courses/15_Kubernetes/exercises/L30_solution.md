# C15-L30 Practical assignment: reference solution and marking notes

## Reference solution

`clusters/lab/apps.yaml` (added block):

```yaml
---
apiVersion: kustomize.toolkit.fluxcd.io/v1
kind: Kustomization
metadata:
  name: apps-production
  namespace: flux-system
spec:
  interval: 30s
  dependsOn:
    - name: apps-staging
  path: ./apps/production
  prune: true
  wait: true
  timeout: 3m
  sourceRef:
    kind: GitRepository
    name: flux-system
  decryption:
    provider: sops
    secretRef:
      name: sops-age
```

`apps/production/release.yaml`: a Namespace `production` plus a HelmRelease `web` identical to staging's with `replicaCount: 3` and `image.tag: 1.26-alpine`.

Second secret:

```bash
age-keygen -o second.agekey
PUB1=$(age-keygen -y age.agekey); PUB2=$(age-keygen -y second.agekey)
cat > payments-key.yaml <<'EOF'
apiVersion: v1
kind: Secret
metadata: {name: payments-key, namespace: production}
stringData: {key: lab-only-not-a-real-key}
EOF
sops --encrypt --age "$PUB1,$PUB2" --encrypted-regex '^(data|stringData)$' payments-key.yaml > apps/production/payments-key.enc.yaml
rm payments-key.yaml
SOPS_AGE_KEY_FILE=age.agekey sops --decrypt apps/production/payments-key.enc.yaml | grep key:
SOPS_AGE_KEY_FILE=second.agekey sops --decrypt apps/production/payments-key.enc.yaml | grep key:
```

Promotion: a branch `promote-1.27` changes `tag: 1.26-alpine` to `tag: 1.27-alpine` in `apps/production/release.yaml`; merge and push; `flux get helmreleases -A` shows `production/web` Ready on the new revision.

New fault (example): `sourceRef.name: flux-sytem` produces a message such as "Source not found" on `apps-production`; the fix commit restores `flux-system`.

## Marking notes

- **Core:** production Kustomization depends on staging, uses `wait: true` and decryption; two recipients visible in the `sops:` block; a one-line promotion diff; a genuine fault write-up with CLI output and the fix hash.
- **Quality:** commit messages name the version promoted; no plain secret anywhere in history (`git log -p | grep lab-only` finds nothing for production values); the recommendation justifies with table rows and names a risk.
- **Common errors:** encrypting with one recipient only; committing the plain `payments-key.yaml` before encrypting (then the value is in history and must be rotated); forgetting `namespace` in the Secret so it lands in `default`; creating the production Kustomization without `decryption` so the encrypted file is applied as-is and fails validation.
- **Stretch:** an `ImageRepository`/`ImagePolicy`/`ImageUpdateAutomation` trio for dev; an `Alert` that sends `Ready=False` events to a webhook.
