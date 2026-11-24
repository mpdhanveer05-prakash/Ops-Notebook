---
id: C23-L04
title: "Backstage architecture and a local portal"
course: C23
module: C23-M2
lesson_number: 4
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

Backstage is the CNCF reference implementation of a developer portal. This lesson builds a working Backstage portal for Brewbase on a local kind cluster: scaffolding the app, configuring PostgreSQL and Git integration, setting up authentication, and deploying to Kubernetes. The portal built here is the foundation for the catalog (C23-L05), TechDocs (C23-L06), and software templates (C23-L09).

## 2. Prerequisites

- C23-L01: What platform engineering is and when you need it
- C12-L13: Container images and registries

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the Backstage frontend, backend, plugin, and database architecture
2. Create, configure, and run a Backstage app locally with PostgreSQL and Git integration
3. Configure authentication and app-config layering for different environments
4. Package Backstage as a container image and deploy it to kind

## 4. Conceptual explanation

### Backstage architecture

Backstage is a monorepo-based React/Node.js application:

```
Backstage app
├── packages/
│   ├── app/            # React frontend (Vite + Material UI)
│   └── backend/        # Node.js backend (new backend system)
└── plugins/            # Additional functionality (catalog, scaffolder, etc.)
```

**Frontend (packages/app):**
- React application with Material UI
- Plugins are React components registered via the new frontend system
- Each plugin contributes pages, widgets, and sidebar items

**Backend (packages/backend):**
- Node.js application using the new backend system (introduced in Backstage 1.21+)
- Backend modules register services, APIs, and processors
- Key backend services: catalog processing engine, scaffolder task broker, auth provider

**New backend system:** The `@backstage/backend-defaults` package provides a standardized way to configure backend modules. The older pattern (manual plugin registration) is deprecated; the new system uses `backend.add(import('@backstage/plugin-catalog-backend'))` syntax.

**Database:** Backstage uses PostgreSQL in production. SQLite is supported for development but loses data on restart. For this lab: PostgreSQL in Docker Compose.

### App-config layering

Backstage merges multiple `app-config.yaml` files:
```
app-config.yaml         # base config (committed)
app-config.local.yaml   # local overrides (gitignored, secrets)
app-config.production.yaml  # production overrides
```

Environment variables are substituted with `${VAR_NAME}` syntax.

```yaml
# app-config.yaml
app:
  title: Brewbase Platform
  baseUrl: http://localhost:3000

backend:
  baseUrl: http://localhost:7007
  database:
    client: pg
    connection:
      host: ${POSTGRES_HOST}
      port: 5432
      user: ${POSTGRES_USER}
      password: ${POSTGRES_PASSWORD}
      database: backstage

integrations:
  gitea:
    - host: localhost:3000
      token: ${FORGEJO_TOKEN}

auth:
  environment: development
  providers:
    guest: {}  # Allow guest access locally
```

### Authentication providers

For local development: `guest` provider (no credentials required). For teams: Git provider (Forgejo/GitHub/GitLab OAuth). For production GCC: Azure AD or Okta.

```typescript
// packages/backend/src/index.ts (new backend system)
import { createBackend } from '@backstage/backend-defaults';

const backend = createBackend();
backend.add(import('@backstage/plugin-auth-backend'));
backend.add(import('@backstage/plugin-auth-backend-module-guest-provider'));
backend.start();
```

## 5. Architecture and working principles

```mermaid
graph TD
    BROWSER["Browser\n(port 3000)"]
    FRONTEND["Backstage frontend\n(React, packages/app)"]
    BACKEND["Backstage backend\n(Node.js, packages/backend)"]
    PG["PostgreSQL\n(catalog data)"]
    FORGEJO["Forgejo Git server\n(catalog-info.yaml, templates)"]
    KIND["kind cluster\n(Backstage Deployment)"]

    BROWSER --> FRONTEND --> BACKEND --> PG
    BACKEND --> FORGEJO
    KIND --> FRONTEND & BACKEND

    style BACKEND fill:#1565c0,color:#fff
    style KIND fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The upgrade cadence problem:** Backstage releases new versions weekly (patch) and monthly (minor). A GCC team that skipped 6 months of updates then needed to upgrade 24 minor versions at once to get a security fix. The upgrade took 3 days and broke 4 plugins. Industry practice: monthly minor version bumps with automated dependency updates (Renovate or Dependabot). Keeping plugins and core in sync is the highest-maintenance burden of running Backstage.

**The PostgreSQL migration:** A team started with SQLite for speed and later had to migrate to PostgreSQL. All catalog data was lost in the migration (expected — Backstage re-crawls catalog-info.yaml files and rebuilds the catalog on startup). The lesson: start with PostgreSQL from day one; the extra 30 minutes of setup saves a migration.

**The broken auth provider:** A GCC team configured Azure AD auth. During their first demo (attended by 40 engineers), the Azure AD tenant admin had not approved the OAuth app. Everyone was redirected to an Azure error page. Fix: test the full auth flow with a non-platform-team user before any demo. The guest provider is safer for initial demos.

## 7. Technical demonstration

```bash
# Step 1: Install Backstage CLI and scaffold the app
npm install -g @backstage/cli
npx @backstage/create-app@latest --skip-install
cd brewbase-platform
npm install

# Step 2: Start Forgejo locally (Git server for catalog discovery)
docker run -d \
  -p 3001:3000 -p 2222:22 \
  -v forgejo_data:/data \
  --name forgejo \
  codeberg.org/forgejo/forgejo:9

# Step 3: Start PostgreSQL
docker run -d \
  -p 5432:5432 \
  -e POSTGRES_USER=backstage \
  -e POSTGRES_PASSWORD=backstage \
  -e POSTGRES_DB=backstage \
  --name backstage-pg \
  postgres:16

# Step 4: Configure app-config.local.yaml
cat > app-config.local.yaml <<EOF
backend:
  database:
    client: pg
    connection:
      host: localhost
      port: 5432
      user: backstage
      password: backstage
      database: backstage

integrations:
  gitea:
    - host: localhost:3001
      token: "your-forgejo-token"
EOF

# Step 5: Start Backstage locally
npm run dev
# Frontend: http://localhost:3000
# Backend: http://localhost:7007

# Step 6: Build container image
npm run build
npm run build:image -- --tag brewbase-backstage:local

# Step 7: Deploy to kind
kind load docker-image brewbase-backstage:local
kubectl apply -f k8s/backstage-deployment.yaml
```

## 8. Hands-on lab

**Lab C23-LAB04: A Brewbase portal on your laptop**

Scaffold a Backstage app, connect it to PostgreSQL and Forgejo, configure guest sign-in, build an image, and deploy it to kind behind a Gateway API route.

**Success criteria:**
- Backstage accessible in the browser at `http://backstage.local`
- Sign-in works (guest provider for local dev)
- Backstage backend connects to PostgreSQL (no SQLite warnings in logs)
- Forgejo integration: Backstage can read a `catalog-info.yaml` from a Forgejo repo

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Using SQLite in production | Catalog data lost on pod restart | Configure PostgreSQL from the start |
| Skipping plugin compatibility check during upgrade | Plugins break on Backstage version bump | Check plugin compatibility table before upgrading; use `backstage-cli versions:bump` |
| Hardcoding secrets in app-config.yaml | Secrets in Git | Use `${ENV_VAR}` substitution; keep secrets in app-config.local.yaml or Kubernetes Secrets |

## 10. Best practices

1. **Start with PostgreSQL** — configure it from day one; SQLite is for quick demos only.
2. **Use app-config layering** — base config committed, local overrides gitignored, environment-specific overrides in Kubernetes Secrets.
3. **Pin Backstage version** — use a specific version tag, not `latest`; use Renovate for monthly bumps.
4. **Test auth with a non-admin user** — platform team accounts often have elevated permissions that hide auth issues real users will encounter.
5. **Keep the deployment simple** — a single Backstage deployment with 2 replicas and a PostgreSQL statefulset is enough for a GCC; do not over-engineer the deployment before usage patterns are clear.

## 11. Knowledge check

1. The Backstage "new backend system" (introduced in 1.21+) changes plugin registration by:
   a) Moving plugins to a separate process
   b) Using `backend.add(import(...))` syntax with standardised backend modules instead of manual plugin registration, making configuration more consistent and upgrades easier
   c) Requiring all plugins to be rewritten in TypeScript
   d) Moving plugin configuration from app-config.yaml to Kubernetes ConfigMaps

2. The recommended database for a production Backstage deployment is:
   a) SQLite — simpler to operate than PostgreSQL
   b) PostgreSQL — the catalog data must persist across pod restarts; SQLite stores data in a file that is lost when the pod restarts
   c) MySQL — the most compatible with Backstage plugins
   d) Redis — for high-performance catalog queries

3. App-config layering in Backstage works by:
   a) Replacing the previous config file with the next one
   b) Merging `app-config.yaml`, `app-config.local.yaml`, and `app-config.production.yaml` in order, with later files overriding earlier ones — allowing environment-specific secrets to be kept out of the committed base config
   c) Loading only the config file that matches the current NODE_ENV
   d) Requiring manual selection of which config file to use at startup

4. The correct approach for Backstage authentication in a local development environment is:
   a) Configure the production auth provider with test credentials
   b) Use the guest provider — it allows anyone to sign in without credentials, which is appropriate for local development; production environments should use a real auth provider (Git OAuth, Azure AD, Okta)
   c) Disable authentication entirely in local development
   d) Use username/password authentication with a local user database

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Scaffold a Backstage app and deploy it to kind with PostgreSQL. Write a brief (1 page) on: what commands you ran, where you ran into friction, and what you would add to the golden path to make this repeatable in < 30 minutes.
2. Configure two app-config files: `app-config.yaml` (base, no secrets) and `app-config.local.yaml` (local overrides with PostgreSQL credentials and Forgejo token). Add a third file `app-config.kind.yaml` for the kind deployment that overrides `baseUrl` with the in-cluster URL. Document which values must be in a Kubernetes Secret vs. a ConfigMap.
3. Research the difference between Backstage's self-hosted architecture and commercial Backstage distributions (Roadie, Spotify Portal, Janus IDP by Red Hat). What capabilities do they add? What is the total cost of ownership difference for a 50-engineer GCC over 3 years? Under what circumstances would a commercial distribution be the right choice?

## 13. Lesson summary

Backstage is a React frontend and Node.js backend application backed by PostgreSQL. The new backend system standardizes plugin registration with `backend.add()` syntax. App-config layering separates base configuration (committed) from environment-specific secrets (Kubernetes Secrets or local overrides). The local development setup uses PostgreSQL, a Forgejo Git server, and the guest auth provider. For production, migrate to a real auth provider and use Kubernetes Secrets for credentials. The monthly upgrade cadence is Backstage's highest maintenance burden — automate it with Renovate from day one.

## 14. Further learning

- [Backstage documentation](https://backstage.io/docs/) — official reference
- [Backstage new backend system](https://backstage.io/docs/backend-system/) — migration guide
- [Backstage upgrade helper](https://backstage.github.io/upgrade-helper/) — version-to-version diff tool
- [Running Backstage in production](https://backstage.io/docs/deployment/docker) — Docker and Kubernetes deployment guide
