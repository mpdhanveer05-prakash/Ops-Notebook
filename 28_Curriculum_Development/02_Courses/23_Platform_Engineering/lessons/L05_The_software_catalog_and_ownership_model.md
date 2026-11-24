---
id: C23-L05
title: "The software catalog and ownership model"
course: C23
module: C23-M2
lesson_number: 5
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

The Backstage software catalog is the foundation of everything the portal provides — it is the registry of every service, API, database, and team in the organisation. This lesson models Brewbase in the catalog, registers OpenAPI specifications, and configures discovery so the catalog stays current automatically without manual updates.

## 2. Prerequisites

- C23-L04: Backstage architecture and a local portal

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Model Brewbase with Component, API, Resource, System, Domain, Group, and User entities
2. Configure catalog discovery from the Forgejo Git server
3. Register API definitions (OpenAPI for orders-api and inventory-api) and show provider/consumer relations
4. Define and enforce ownership and lifecycle metadata conventions

## 4. Conceptual explanation

### Catalog entity kinds

Backstage's catalog is built from typed entities described in `catalog-info.yaml` files:

| Kind | Purpose | Brewbase example |
|---|---|---|
| **Component** | A software component (service, library, website) | orders-api, inventory-api, worker, frontend |
| **API** | An interface (OpenAPI, gRPC, AsyncAPI) | orders-api REST API, inventory-api REST API |
| **Resource** | Physical or managed infrastructure | brewbase-db (PostgreSQL), brewbase-cache (Redis) |
| **System** | A group of related components | Brewbase ordering system |
| **Domain** | A group of related systems | Brewbase (the product) |
| **Group** | A team or organisation unit | orders-team, platform-team |
| **User** | An individual (linked to Group) | priya@brewbase.example |

### Entity relations

Entities are connected through typed relations:

```
Component --[dependsOn]--> Resource (orders-api depends on brewbase-db)
Component --[providesApi]--> API (orders-api provides OrdersAPI)
Component --[consumesApi]--> API (frontend consumes OrdersAPI)
Component --[partOf]--> System (orders-api is part of Brewbase ordering system)
System --[partOf]--> Domain (ordering system is part of Brewbase domain)
Group --[memberOf]--> Group (orders-team is part of brewbase-engineering)
```

### A complete catalog-info.yaml for orders-api

```yaml
# orders-api/catalog-info.yaml
apiVersion: backstage.io/v1alpha1
kind: Component
metadata:
  name: orders-api
  title: Brewbase Orders API
  description: REST API for creating and managing coffee orders
  annotations:
    backstage.io/kubernetes-id: orders-api
    backstage.io/kubernetes-namespace: brewbase-production
    forgejo.io/project-slug: brewbase/orders-api
    argocd/app-name: brewbase-orders-api
  tags:
    - node
    - rest
    - critical
  links:
    - url: http://grafana.local/d/orders-api
      title: Grafana Dashboard
      icon: dashboard
spec:
  type: service
  lifecycle: production
  owner: group:orders-team
  system: system:brewbase-ordering
  dependsOn:
    - resource:brewbase-db
    - component:inventory-api
  providesApis:
    - orders-api
---
apiVersion: backstage.io/v1alpha1
kind: API
metadata:
  name: orders-api
  description: REST API for Brewbase orders
  annotations:
    backstage.io/definition-at-location: 'url:http://localhost:3000/openapi.yaml'
spec:
  type: openapi
  lifecycle: production
  owner: group:orders-team
  definition:
    $text: './openapi.yaml'
```

### Ownership as a core contract

Ownership in Backstage is enforced through the `spec.owner` field on every entity. The convention:
- Every `Component`, `API`, and `Resource` must have an `owner`
- Owner is a `Group` reference (not a user), because users change but teams persist
- Orphaned entities (no owner, or owner does not exist) are flagged in the catalog

**Why ownership matters for a platform:**
- Incident response: "Who owns this service?" → catalog lookup
- Deprecation campaigns: "Which team needs to migrate from chart v1?" → filter by owner
- Scorecard: "Which services have no TechDocs?" → filter by owner, notify team

### Catalog discovery configuration

Manual catalog registration (typing in a URL) does not scale. Configure automatic discovery:

```yaml
# app-config.yaml
catalog:
  providers:
    forgejo:
      local:  # provider instance name
        host: localhost:3001
        catalogPath: '/catalog-info.yaml'  # file to look for
        filters:
          branch: 'main'
          repository: '.*'  # all repos
        schedule:
          frequency: { minutes: 5 }
          timeout: { minutes: 3 }
  rules:
    - allow: [Component, API, Resource, System, Domain, Group, User]
```

### API documentation: OpenAPI rendering

For `API` entities with `spec.type: openapi`, Backstage renders the OpenAPI spec as interactive documentation in the portal. Teams can browse endpoints, see request/response schemas, and try requests.

```yaml
# catalog-info.yaml (API entity)
apiVersion: backstage.io/v1alpha1
kind: API
metadata:
  name: inventory-api
  description: Inventory management API for Brewbase
spec:
  type: openapi
  lifecycle: production
  owner: group:inventory-team
  definition:
    $text: 'https://localhost:3001/brewbase/inventory-api/raw/branch/main/openapi.yaml'
```

Backstage fetches the OpenAPI YAML from the Git repository and renders it. API consumer/provider relations are shown in a visual graph.

## 5. Architecture and working principles

```mermaid
graph TD
    FORGEJO["Forgejo repos\n(catalog-info.yaml in every repo)"]
    DISC["Catalog discovery\n(every 5 minutes)"]
    PROC["Catalog processor\n(validates, resolves relations)"]
    PG["PostgreSQL\n(entity storage)"]
    PORTAL["Backstage portal\n(entity pages, system diagrams)"]
    GITHUB_ORG["Forgejo org\n(groups and users)"]

    FORGEJO --> DISC --> PROC --> PG --> PORTAL
    GITHUB_ORG --> DISC

    style PROC fill:#1565c0,color:#fff
    style PG fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The orphaned entity problem:** A platform team deployed a catalog with 42 components. After 3 months, 11 components had orphaned owners (teams that had been renamed or merged). These 11 components had no owner — when an incident occurred on one of them, no one claimed ownership. The fix: a weekly job that queries the catalog API for orphaned entities and sends a Slack notification to the platform team. The rule: an entity that is orphaned for >7 days is removed from the catalog.

**The 5-minute discovery that saved a postmortem:** During a Brewbase incident, the IC used the catalog's dependency graph to find all services that depended on inventory-api (the failing service). The catalog showed 3 consumers: orders-api, analytics-service, and the mobile-bff. Without the catalog, the IC would have had to search the codebase manually. The 5-minute discovery interval meant the graph was always current.

**The OpenAPI contract that caught a breaking change:** A team changed the response schema of `GET /api/orders/{id}` and deployed to staging. Backstage's API entity showed the old schema. The integration test team noticed the schema mismatch in the portal. The breaking change was caught before production. The lesson: OpenAPI specs in the catalog are the source of truth for API contracts; keeping them in sync with the code is non-negotiable.

## 7. Technical demonstration

```bash
# Step 1: Create catalog-info.yaml for each Brewbase service

# In every Brewbase service repository, add catalog-info.yaml
# (see the template above)

# Step 2: Create System and Domain entities
cat > catalog-system.yaml <<EOF
apiVersion: backstage.io/v1alpha1
kind: System
metadata:
  name: brewbase-ordering
  description: The core ordering system for Brewbase
spec:
  owner: group:platform-team
  domain: domain:brewbase

---
apiVersion: backstage.io/v1alpha1
kind: Domain
metadata:
  name: brewbase
  description: The Brewbase coffee ordering product
spec:
  owner: group:platform-team
EOF

# Step 3: Create Group and User entities
cat > catalog-org.yaml <<EOF
apiVersion: backstage.io/v1alpha1
kind: Group
metadata:
  name: orders-team
  description: Team responsible for order processing
spec:
  type: team
  members: [priya, arjun]
  parent: group:brewbase-engineering

---
apiVersion: backstage.io/v1alpha1
kind: User
metadata:
  name: priya
spec:
  memberOf: [orders-team]
  profile:
    displayName: Priya Sharma
    email: priya@brewbase.example
EOF

# Step 4: Register the system and org entities in Backstage
# (Add to catalog providers or manual registration)

# Step 5: Verify the catalog shows the system diagram
# In Backstage portal: Components > orders-api > Relations
# Should show: dependsOn brewbase-db, consumedBy frontend, providesApis OrdersAPI
```

## 8. Hands-on lab

**Lab C23-LAB05: Every Brewbase part has an owner**

Write catalog-info.yaml descriptors for all Brewbase components, APIs, and resources. Model three teams (orders, inventory, platform). Enable discovery from the Forgejo organisation. Render both OpenAPI specifications.

**Success criteria:**
- System diagram in the portal with no orphaned entities
- Every component, API, and resource has an owner
- OpenAPI documentation renders for both orders-api and inventory-api
- Dependency graph shows correct relations (orders-api → brewbase-db, orders-api → inventory-api)

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Owner is a User, not a Group | When the user leaves, the entity is orphaned | Always use `group:team-name` as owner, not `user:person-name` |
| `catalog-info.yaml` not at repo root | Discovery does not find it | Check the discovery `catalogPath` config; ensure the file is at the specified path |
| API definition URL returns 404 | API page is blank; no OpenAPI rendering | The URL in `spec.definition.$text` must be reachable by the Backstage backend; use internal service URL in Kubernetes |

## 10. Best practices

1. **Every entity must have a Group owner** — teams change, users leave; group ownership survives organisational changes.
2. **Model dependencies explicitly** — `dependsOn`, `consumesApi`, `providesApis` — the system diagram is only as accurate as the metadata.
3. **Keep OpenAPI specs in Git** — the `spec.definition.$text` reference should point to the spec in the service's own repository; this ensures the catalog reflects the actual code.
4. **Alert on orphaned entities** — configure a weekly check; orphaned entities mean unknown ownership in an incident.
5. **Set the `lifecycle` field** — `experimental`, `production`, `deprecated` — this enables scorecard checks and deprecation campaigns (C23-L23).

## 11. Knowledge check

1. The `spec.owner` field on a Backstage Component should be:
   a) A user reference (e.g., `user:priya`) — the individual responsible for the service
   b) A group reference (e.g., `group:orders-team`) — teams persist when individuals leave; group ownership survives organisational change
   c) The name of the team lead
   d) The engineering manager's email address

2. Backstage catalog discovery is preferable to manual registration because:
   a) Manual registration requires admin privileges
   b) Discovery automatically picks up new `catalog-info.yaml` files from Git repositories at a scheduled interval, keeping the catalog current without manual work for every new service
   c) Manual registration does not support API entities
   d) Discovery is required for the Kubernetes plugin to work

3. An "orphaned entity" in the Backstage catalog means:
   a) The entity has no TechDocs
   b) The entity's owner field references a Group that does not exist in the catalog — leaving the entity with no assigned team for incidents, migrations, or scorecard checks
   c) The entity has not been accessed in 30 days
   d) The entity is of type `experimental` lifecycle

4. For an `API` entity to render OpenAPI documentation in the portal, the spec needs:
   a) The OpenAPI YAML content embedded directly in the catalog-info.yaml
   b) A `spec.definition` reference that points to an OpenAPI YAML file accessible by the Backstage backend — either as a `$text` reference to a Git URL or a URL to the service's /openapi.yaml endpoint
   c) A separate API documentation plugin installation
   d) The OpenAPI spec converted to Markdown format

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write `catalog-info.yaml` for all 4 Brewbase services (orders-api, inventory-api, worker, frontend) with correct owners, relations, and lifecycle fields. Write the System and Domain entities. Verify the system diagram in Backstage shows all relations correctly.
2. Imagine Brewbase's catalog has 50 components. Write a script that uses the Backstage catalog API (`GET /api/catalog/entities?filter=kind=Component`) to identify: (a) components with no owner, (b) components with no `spec.dependsOn` (potentially missing dependencies), (c) components with `lifecycle=deprecated` (migration targets). The catalog API returns JSON.
3. Research how GitHub's internal developer portal (the "GitHub Developer Hub") evolved from Backstage. What did GitHub change about the data model? What is different about their ownership model? What can you learn from their approach for designing your own catalog conventions?

## 13. Lesson summary

The Backstage software catalog is the foundation of the portal. Every component, API, resource, system, domain, group, and user is modelled as an entity with typed relations. Ownership is mandatory: every entity must have a Group owner. Discovery configuration crawls Git repositories every 5 minutes, keeping the catalog current without manual registration. API entities render OpenAPI documentation and show consumer/provider relations in a visual graph. Conventions matter: enforce lifecycle, owner, and dependency metadata from day one; orphaned entities mean unknown ownership in incidents.

## 14. Further learning

- [Backstage catalog model](https://backstage.io/docs/features/software-catalog/descriptor-format) — entity kinds and relations
- [Backstage catalog discovery](https://backstage.io/docs/features/software-catalog/configuration) — discovery providers
- [Backstage API documentation](https://backstage.io/docs/features/software-catalog/api-entities) — OpenAPI rendering
