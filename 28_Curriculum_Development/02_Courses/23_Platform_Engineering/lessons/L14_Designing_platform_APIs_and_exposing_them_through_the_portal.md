---
id: C23-L14
title: "Designing platform APIs and exposing them through the portal"
course: C23
module: C23-M4
lesson_number: 14
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

A self-service infrastructure API is only useful if developers can discover it and use it without reading source code. This lesson teaches how to design a platform API (the BrewbaseDatabase XRD versioning strategy), and how to expose it through the Backstage portal so that developers see a form, not a YAML resource.

## 2. Prerequisites

- C23-L13: Crossplane providers, managed resources and compositions
- C23-L09: Software templates with the Backstage scaffolder

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Design a platform API: schema, versioning, approval gates, and feedback signals
2. Version an XRD without breaking existing claims
3. Expose an infrastructure API through a Backstage template with an approval step
4. Connect the template output to the Crossplane API to provision infrastructure

## 4. Conceptual explanation

### Platform API design principles

A platform API is a contract between the platform team and development teams. It should:

1. **Expose intent, not implementation** — `spec.size: small` not `spec.resources.limits.cpu: 500m`. Teams should not need to know how the platform fulfils the request.
2. **Be stable across versions** — teams depend on the API; breaking changes require a migration strategy.
3. **Give immediate feedback** — status conditions must tell teams why a resource is not ready.
4. **Be discoverable** — teams must be able to find the API without asking the platform team.
5. **Have sensible defaults** — a minimal valid claim should work without specifying every field.

### The BrewbaseDatabase API versioning strategy

**v1alpha1 (initial release):**
```yaml
spec:
  size: string  # enum: small, medium, large
```

**v1 (stable release — after 3 months of v1alpha1 usage):**
```yaml
spec:
  size: string              # unchanged from v1alpha1
  connectionPooling: bool   # new field (default: false)
  backupEnabled: bool       # new field (default: false in development, true in production)
```

**Adding a new version to the XRD without breaking v1alpha1 claims:**

```yaml
spec:
  versions:
    - name: v1alpha1
      served: true       # still served (existing claims still work)
      referenceable: false
      schema:
        openAPIV3Schema:
          type: object
          properties:
            spec:
              properties:
                size:
                  type: string
                  enum: [small, medium, large]

    - name: v1
      served: true
      referenceable: true   # new compositions reference v1
      schema:
        openAPIV3Schema:
          type: object
          properties:
            spec:
              properties:
                size:
                  type: string
                  enum: [small, medium, large]
                connectionPooling:
                  type: boolean
                  default: false
                backupEnabled:
                  type: boolean
                  default: false
```

**Conversion webhook (optional for simple cases):** If v1alpha1 and v1 share the same storage version and all new fields have defaults, Kubernetes converts automatically. For breaking changes, a conversion webhook is required. For Brewbase: v1 adds fields with defaults — no conversion webhook needed.

**Deprecation timeline:**
- Month 0: v1alpha1 served, v1 introduced as `referenceable`
- Month 3: announce v1alpha1 deprecation; migration guide published in portal
- Month 6: v1alpha1 `served: false` — existing claims must be migrated

### Approval gates in Backstage templates

The Brewbase database provisioning template adds an approval step for `production` databases:

```yaml
# In the template parameters:
  - title: Environment details
    properties:
      environment:
        type: string
        enum: [development, staging, production]
      requiresApproval:
        type: boolean
        ui:widget: hidden
        # Computed: true when environment is production

# In the template steps:
  steps:
    - id: request-approval
      name: Request platform approval
      if: ${{ parameters.environment === 'production' }}
      action: brewbase:open-approval-request
      input:
        reason: "Production database provisioning for ${{ parameters.serviceName }}"
        approvers: ["group:platform-team"]

    - id: provision-database
      name: Provision database
      action: brewbase:provision-crossplane-claim
      input:
        claimYaml: |
          apiVersion: platform.brewbase.io/v1
          kind: BrewbaseDatabaseClaim
          metadata:
            name: ${{ parameters.claimName }}
            namespace: ${{ parameters.namespace }}
          spec:
            size: ${{ parameters.size }}
            environment: ${{ parameters.environment }}
```

### Connecting the template to the Crossplane API

A custom scaffolder action `brewbase:provision-crossplane-claim` applies the claim to the cluster:

```typescript
// packages/backend/src/scaffolder/provisionCrossplaneClaimAction.ts
import { createTemplateAction } from '@backstage/plugin-scaffolder-node';
import { KubeConfig, CustomObjectsApi } from '@kubernetes/client-node';
import * as yaml from 'js-yaml';

export const createProvisionCrossplaneClaimAction = () =>
  createTemplateAction<{ claimYaml: string; namespace: string }>({
    id: 'brewbase:provision-crossplane-claim',
    description: 'Creates a Crossplane claim in the target namespace',
    schema: {
      input: {
        required: ['claimYaml', 'namespace'],
        properties: {
          claimYaml: { type: 'string', description: 'YAML of the claim to create' },
          namespace: { type: 'string' },
        },
      },
    },
    async handler(ctx) {
      const kc = new KubeConfig();
      kc.loadFromCluster(); // runs inside Kubernetes
      const client = kc.makeApiClient(CustomObjectsApi);

      const claim = yaml.load(ctx.input.claimYaml) as any;
      const group = 'platform.brewbase.io';
      const version = 'v1';
      const plural = 'brewbasedatabaseclaims';

      await client.createNamespacedCustomObject(
        group, version, ctx.input.namespace, plural, claim
      );

      ctx.logger.info(`Claim ${claim.metadata.name} created in ${ctx.input.namespace}`);
      ctx.output('claimName', claim.metadata.name);
    },
  });
```

### Portal discoverability: registering the API in the catalog

Each infrastructure API is registered as a Backstage API entity:

```yaml
# catalog-info-database-api.yaml
apiVersion: backstage.io/v1alpha1
kind: API
metadata:
  name: brewbase-database-api
  description: Self-service PostgreSQL database provisioning for Brewbase services
  annotations:
    backstage.io/techdocs-ref: dir:.
spec:
  type: crossplane-xrd
  lifecycle: production
  owner: group:platform-team
  definition: |
    # BrewbaseDatabaseClaim v1 API
    ## Quick start
    ```yaml
    apiVersion: platform.brewbase.io/v1
    kind: BrewbaseDatabaseClaim
    metadata:
      name: my-db
      namespace: my-team
    spec:
      size: small
    ```
```

The API entity appears in the Backstage catalog under "APIs," linked to its TechDocs documentation and to the Backstage template that provisions it.

## 5. Architecture and working principles

```mermaid
graph TD
    PORTAL["Backstage portal\n(API discovery + template form)"]
    TEMPLATE["Scaffolder template\n(form → claim YAML)"]
    APPROVAL["Approval step\n(production only)"]
    ACTION["Custom action:\nbreewbase:provision-crossplane-claim"]
    CLAIM["BrewbaseDatabaseClaim\n(Kubernetes API)"]
    CROSSPLANE["Crossplane controller\n(reconciles claim)"]
    POSTGRESQL["PostgreSQL Helm release\n(brewbase-databases namespace)"]

    PORTAL --> TEMPLATE --> APPROVAL --> ACTION --> CLAIM --> CROSSPLANE --> POSTGRESQL

    style PORTAL fill:#1565c0,color:#fff
    style POSTGRESQL fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The API that exposed implementation details:** A platform team's first BrewbaseDatabase XRD had `spec.postgresql.primary.resources.limits.cpu`. Teams set this wrong (too low or too high) and blamed the platform when their databases were slow. Redesign: `spec.size` only. Teams no longer make resource decisions; the platform enforces size-to-resource mappings. Database performance issues decreased by 60% (teams were no longer misconfiguring resources).

**The portal template that eliminated tickets:** Before the Backstage template, 20 database requests per month went through a ticket queue (average 3 days). After the template: 20 requests self-served in <5 minutes (excluding the production approval step, which took 1 hour). Platform team load reduced by ~15 hours/month.

**The versioning migration:** A platform team released `v1alpha1` of their `BrewbaseDatabase` XRD. 15 teams created claims. 3 months later, the team added `connectionPooling` to `v1`. They gave teams 60 days to migrate. 11 of 15 teams migrated on their own (driven by wanting connection pooling). 4 teams needed a guided migration. No claims broke during the transition because `v1alpha1` remained `served: true` throughout the migration window.

## 7. Technical demonstration

```bash
# Register the database API in the Backstage catalog
kubectl apply -f - <<EOF
apiVersion: v1
kind: ConfigMap
metadata:
  name: brewbase-database-api-catalog
  namespace: backstage
data:
  catalog-info.yaml: |
    apiVersion: backstage.io/v1alpha1
    kind: API
    metadata:
      name: brewbase-database-api
      description: Self-service PostgreSQL database provisioning
    spec:
      type: crossplane-xrd
      lifecycle: production
      owner: group:platform-team
      definition: |
        BrewbaseDatabaseClaim v1
        Required: spec.size (small|medium|large)
        Optional: spec.connectionPooling (default: false)
        Optional: spec.backupEnabled (default: false)
EOF

# Check XRD versioning
kubectl get xrd brewbasedatabases.platform.brewbase.io \
  -o jsonpath='{.spec.versions[*].name}'
# Output: v1alpha1 v1

# Check which versions are served
kubectl get xrd brewbasedatabases.platform.brewbase.io \
  -o jsonpath='{range .spec.versions[*]}{.name}: served={.served}, referenceable={.referenceable}{"\n"}{end}'

# Create a database via Backstage template
# (In the portal: Create... > Brewbase Database > fill form > Run)
# Or directly:
kubectl apply -f - <<EOF
apiVersion: platform.brewbase.io/v1
kind: BrewbaseDatabaseClaim
metadata:
  name: loyalty-db
  namespace: loyalty-team
spec:
  size: small
  connectionPooling: false
  backupEnabled: false
  environment: development
EOF

# Check status
kubectl get brewbasedatabaseclaims -n loyalty-team -w
```

## 8. Hands-on lab

**Lab C23-LAB14: Database on demand through the portal**

Add `v1` to the BrewbaseDatabase XRD (with `connectionPooling` field), register the API in the Backstage catalog, and create a Backstage template that provisions a database via the portal with an approval gate for production.

**Success criteria:**
- XRD has both `v1alpha1` (served) and `v1` (served, referenceable) versions
- API entity registered in Backstage catalog with TechDocs
- Template in portal: "Provision a Brewbase Database" with environment picker and approval gate
- Template creates a `BrewbaseDatabaseClaim` in the team's namespace via custom action
- Existing `v1alpha1` claims still work after XRD update

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Removing a served XRD version | Existing claims using that version stop working | Never remove a served version until all claims using it are migrated |
| Backstage action requires cluster-admin | Security risk | Scope the scaffolder's service account to only the custom resource groups it needs |
| Template creates claim in wrong namespace | Claim not visible to team | Use `OwnerPicker` and namespace list from team's catalog entity |

## 10. Best practices

1. **Keep the XRD API surface minimal** — start with `spec.size` only; add fields only when multiple teams ask for them; every field is a commitment to maintain.
2. **Never remove a served version without a migration window** — announce deprecation at least 60 days before `served: false`.
3. **API entities in the catalog** — register every platform API as a Backstage API entity; this is how teams discover what the platform offers without opening a ticket or messaging the platform channel.
4. **Gate production provisioning** — a human review for production database requests prevents accidental large-scale provisioning; automate everything else.
5. **Status conditions must be human-readable** — `cannot create Helm release: chart not found` is better than `Synced: False`; teams should be able to self-diagnose from the status.

## 11. Knowledge check

1. The difference between `served: true` and `referenceable: true` on an XRD version is:
   a) `served` controls access; `referenceable` controls billing
   b) `served: true` means the API server will accept and return resources of that version; `referenceable: true` means compositions can reference this version as the storage version — only one version can be referenceable at a time, and it is the version that compositions write to
   c) `served` is for teams; `referenceable` is for the platform team
   d) They are synonyms

2. Exposing `spec.size` instead of `spec.resources.limits.cpu` in the platform API is valuable because:
   a) Size strings are easier to validate than CPU strings
   b) Teams declare intent (small/medium/large), not implementation details — the platform team controls the size-to-resource mapping and can change it without changing the API; teams cannot misconfigure resources by setting them too low or too high
   c) Size strings are required by Crossplane compositions
   d) CPU limits cannot be specified in XRDs

3. An approval gate in a Backstage template for production database provisioning is best implemented as:
   a) A Kyverno policy that blocks all production claims
   b) A template step that runs only when `environment === 'production'`, which calls a custom action that opens an approval request (e.g., a PR, a ticket, or a notification to the platform team) before the provisioning step runs
   c) A manual process outside of the template
   d) A Backstage permission plugin policy

4. Registering an infrastructure API as a Backstage API entity is valuable because:
   a) It is required by Crossplane
   b) Teams can discover what infrastructure APIs the platform offers through the portal (search, browse, TechDocs), reducing the need to ask the platform team for a list of available services
   c) API entities trigger automatic provisioning
   d) It is required for the Backstage Kubernetes plugin to work

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Design the full platform API catalogue for Brewbase: list every infrastructure type the platform team should expose as a self-service API (database, cache, namespace, secrets store, message queue, object storage). For each: write the minimal XRD `spec` fields, the approval policy, and the day-2 migration plan for when the XRD adds new fields.
2. Write a Backstage template for provisioning a `BrewbaseCacheClaim` (Redis). The template should: (a) show the cache size options, (b) link to the API TechDocs, (c) run the custom action to create the claim, (d) output the connection secret name. What fields does the XRD need? Write the XRD YAML.
3. Research how Backstage handles approval workflows natively (Backstage has a `@backstage/plugin-scaffolder-backend-module-github` action called `github:webhook` and third-party approval integrations). What is the simplest way to add a human approval step between template steps? Is it a synchronous wait (the template pauses until approved) or an asynchronous flow (the template creates a request and teams provision later)? What are the trade-offs?

## 13. Lesson summary

Platform API design follows one rule: expose intent, not implementation. The BrewbaseDatabase API exposes `spec.size`; the composition maps size to resources. XRD versioning uses `served` (is the version accessible?) and `referenceable` (do compositions write to this version?). Adding v1 without breaking v1alpha1 requires keeping v1alpha1 `served: true` for the full migration window. The Backstage portal makes the API discoverable: an API entity with TechDocs, linked to a template that provisions via a custom action. Production gates are template steps, not bureaucracy — they run only when needed and auto-approve for lower environments.

## 14. Further learning

- [Crossplane XRD versioning](https://docs.crossplane.io/latest/concepts/composite-resource-definitions/#versioning) — official reference
- [Backstage API entity](https://backstage.io/docs/features/software-catalog/descriptor-format#kind-api) — catalog API kind
- [Backstage scaffolder conditional steps](https://backstage.io/docs/features/software-templates/writing-templates#conditional-steps) — `if` expressions in templates
