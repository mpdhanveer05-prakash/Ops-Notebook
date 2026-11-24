---
id: C23-L09
title: "Software templates with the Backstage scaffolder"
course: C23
module: C23-M3
lesson_number: 9
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

The Backstage scaffolder turns the golden path specification into a self-service experience: a developer fills in a form in the portal, clicks Run, and receives a production-ready repository in 15 minutes. This lesson implements the Brewbase Node.js service template with parameter forms, skeleton templating, Forgejo publishing, and a custom action for catalog registration.

## 2. Prerequisites

- C23-L08: Designing golden paths
- C23-L05: The software catalog and ownership model

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Write a Backstage template with parameter forms, steps, and outputs
2. Use built-in actions to fetch, template, publish to the Git server, and register the catalog entry
3. Write and test a custom scaffolder action
4. Test templates with dry runs and automated checks before publishing

## 4. Conceptual explanation

### Template entity structure

A Backstage template is a `Template` kind entity registered in the catalog. It has three sections:

```yaml
apiVersion: scaffolder.backstage.io/v1beta3
kind: Template
metadata:
  name: brewbase-nodejs-service
  title: Brewbase Node.js API service
  description: Creates a production-ready Node.js API with CI, Helm, and Argo CD
  tags: [nodejs, recommended]
spec:
  owner: group:platform-team
  type: service

  # 1. Parameters: the form the developer fills in
  parameters:
    - title: Service details
      required: [serviceName, owner, description]
      properties:
        serviceName:
          title: Service name
          type: string
          description: Lowercase hyphenated name (e.g., loyalty-api)
          pattern: '^[a-z][a-z0-9-]*$'
          ui:autofocus: true
        owner:
          title: Owning team
          type: string
          ui:field: OwnerPicker
          ui:options:
            catalogFilter:
              kind: Group
        description:
          title: Description
          type: string
          maxLength: 200
        namespace:
          title: Kubernetes namespace
          type: string
          default: brewbase-production
          enum: [brewbase-production, brewbase-staging]

  # 2. Steps: the actions the scaffolder runs
  steps:
    - id: fetch-template
      name: Fetch skeleton
      action: fetch:template
      input:
        url: ./skeleton
        values:
          serviceName: ${{ parameters.serviceName }}
          owner: ${{ parameters.owner }}
          description: ${{ parameters.description }}
          namespace: ${{ parameters.namespace }}

    - id: publish
      name: Publish to Forgejo
      action: publish:gitea
      input:
        repoUrl: localhost:3001?owner=brewbase&repo=${{ parameters.serviceName }}
        defaultBranch: main
        description: ${{ parameters.description }}

    - id: register
      name: Register in catalog
      action: catalog:register
      input:
        repoContentsUrl: ${{ steps.publish.output.repoContentsUrl }}
        catalogInfoPath: '/catalog-info.yaml'

  # 3. Outputs: links shown after completion
  output:
    links:
      - title: Repository
        url: ${{ steps.publish.output.remoteUrl }}
      - title: Open in catalog
        icon: catalog
        entityRef: ${{ steps.register.output.entityRef }}
```

### Skeleton directory and Nunjucks templating

The `skeleton/` directory contains the template files. Variables from `parameters` are injected using Nunjucks syntax `${{ values.variable }}`:

```
skeleton/
├── catalog-info.yaml
├── Dockerfile
├── package.json
├── src/index.js
└── helm/
    └── brewbase-service/
        ├── Chart.yaml
        └── values.yaml
```

```yaml
# skeleton/catalog-info.yaml
apiVersion: backstage.io/v1alpha1
kind: Component
metadata:
  name: ${{ values.serviceName }}
  description: ${{ values.description }}
spec:
  type: service
  lifecycle: experimental
  owner: ${{ values.owner }}
  system: system:brewbase-ordering
```

```dockerfile
# skeleton/Dockerfile
FROM node:22-alpine3.20
WORKDIR /app
COPY package*.json ./
RUN npm ci --only=production
COPY src/ ./src/
USER node
EXPOSE 3000
CMD ["node", "src/index.js"]
```

### Custom scaffolder action

Custom actions extend the scaffolder for Brewbase-specific steps (e.g., opening a registration PR, sending a Slack notification):

```typescript
// packages/backend/src/scaffolder/openRegistrationPrAction.ts
import { createTemplateAction } from '@backstage/plugin-scaffolder-node';

export const createOpenRegistrationPrAction = () =>
  createTemplateAction<{ repoUrl: string; serviceName: string }>({
    id: 'brewbase:open-registration-pr',
    description: 'Opens a PR to register the new service in the platform manifest',
    schema: {
      input: {
        required: ['repoUrl', 'serviceName'],
        properties: {
          repoUrl: { type: 'string' },
          serviceName: { type: 'string' },
        },
      },
    },
    async handler(ctx) {
      ctx.logger.info(`Opening registration PR for ${ctx.input.serviceName}`);
      // ... call Forgejo API to create PR
      ctx.output('prUrl', `https://localhost:3001/brewbase/platform/pulls/42`);
    },
  });
```

### Template testing

Before publishing a template, test it:

```bash
# Dry run with the Backstage CLI
npx @backstage/cli template:preview --template ./template.yaml \
  --values '{"serviceName": "test-service", "owner": "group:orders-team"}'

# Check the skeleton output without running any actions
# The preview renders the skeleton with the given values
```

## 5. Architecture and working principles

```mermaid
graph TD
    FORM["Developer fills form\n(service name, owner, namespace)"]
    SCAFFOLDER["Backstage scaffolder\n(executes steps)"]
    SKELETON["Skeleton + Nunjucks\n(generates files)"]
    FORGEJO["Publish to Forgejo\n(new repository)"]
    CATALOG["Register in catalog\n(catalog:register action)"]
    CI["First CI run\n(build, test, push image)"]
    PORTAL["Service appears in portal\n(with TechDocs, Kubernetes tab)"]

    FORM --> SCAFFOLDER --> SKELETON --> FORGEJO --> CATALOG --> PORTAL
    FORGEJO --> CI --> PORTAL

    style SCAFFOLDER fill:#1565c0,color:#fff
    style PORTAL fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The form that prevented typos:** Before the golden path, service names were inconsistently cased (`OrdersAPI`, `orders_api`, `orders-api`). The template form added `pattern: '^[a-z][a-z0-9-]*$'` validation. After 100 services created with the template: zero naming inconsistencies in the catalog.

**The custom action that saved 20 minutes:** A GCC platform team added a custom `brewbase:notify-slack` action to their template. After every new service creation, a message was sent to `#platform-wins`: "New service `loyalty-api` created by Priya from orders-team. First CI run: ✓". This created visibility and celebration around golden path adoption, reinforcing the culture.

**The template regression:** A platform team updated the skeleton's `Chart.yaml` to include a new required annotation. The template was merged without testing. The next developer to use the template got a CI failure on the first build (Helm validation failed on the new annotation). The fix: add a template regression test (CI step that runs the template with test values and validates the output) before merging skeleton changes.

## 7. Technical demonstration

```bash
# Install the scaffolder backend module
# (In packages/backend/src/index.ts, already included with @backstage/backend-defaults)

# Step 1: Create the skeleton directory
mkdir -p templates/brewbase-nodejs-service/skeleton

# Step 2: Write the template YAML (see above)

# Step 3: Register the template in the catalog
# Add to catalog-info.yaml or catalog provider config:
# - ./templates/brewbase-nodejs-service/template.yaml

# Step 4: Test locally
# In Backstage portal: Create... > Brewbase Node.js API service
# Fill in the form; click Run
# Watch the step execution log
# Verify: new repository created in Forgejo; entity visible in catalog

# Step 5: Run the template dry-run
npx @backstage/cli template:preview \
  --template ./templates/brewbase-nodejs-service/template.yaml \
  --values '{"serviceName":"loyalty-api","owner":"group:orders-team","description":"Loyalty points service","namespace":"brewbase-production"}'

# Expected output: rendered skeleton files, no publish/register steps executed
```

## 8. Hands-on lab

**Lab C23-LAB09: A "new Brewbase service" template**

Implement the golden-path specification as a Backstage template that creates a repository in Forgejo with source, Dockerfile, CI workflow, Helm chart, and catalog descriptor, plus one custom action that opens a registration pull request.

**Success criteria:**
- Template runs without errors from the Backstage portal
- New service repository created in Forgejo with all golden path files
- Catalog entity registered (service appears in Backstage catalog)
- First CI run passes and publishes a container image
- Custom action opens a registration PR in the platform repository

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Nunjucks variable misspelling in skeleton | Skeleton file contains literal `${{ values.serviceName }}` text | Validate with template dry-run before publishing |
| `publish:gitea` action missing Forgejo token scope | Publish step fails with 403 | Forgejo token needs `repo` scope (create repository + push) |
| Template not registered in catalog | Template does not appear in the portal's Create menu | Register the template YAML via catalog discovery or manual location |

## 10. Best practices

1. **Validate templates with dry-run before publishing** — catch skeleton variable errors before developers encounter them.
2. **Add a template regression test to CI** — a CI step that runs the template with test values and validates the output catches skeleton breakage before merge.
3. **Keep the skeleton minimal** — only include files that every service needs; optional files confuse developers.
4. **Use `OwnerPicker` for the owner field** — it shows only existing groups from the catalog, preventing orphaned entity creation.
5. **Output the repository URL and catalog link** — always include the two most useful links in the template output; developers should not need to search for the new service.

## 11. Knowledge check

1. In a Backstage template, the `skeleton/` directory contains:
   a) The Backstage template YAML descriptor
   b) Template files with Nunjucks variables that are rendered with the developer's form values to produce the new service's initial files
   c) The Helm chart for the template itself
   d) The catalog-info.yaml for the template

2. The `catalog:register` action in a template step:
   a) Creates a new Backstage plugin for the catalog
   b) Registers the new service's `catalog-info.yaml` in the Backstage catalog so it appears as an entity immediately after the template run, without waiting for the discovery crawler
   c) Validates the catalog descriptor before publishing
   d) Sends the new service's metadata to an external registry

3. A custom scaffolder action is useful when:
   a) The template needs more than 5 steps
   b) The template needs a step that the built-in actions do not support (e.g., opening a PR in a specific repository, sending a Slack notification, calling an internal API)
   c) The template needs to publish to multiple Git repositories
   d) The template parameters include more than 10 fields

4. Template regression testing (running the template in CI and validating the output) prevents:
   a) Developers from creating duplicate service names
   b) Skeleton file errors (Nunjucks variable mistakes, missing files, broken Helm chart) from reaching developers — the CI step catches them before merge
   c) Backstage upgrades from breaking the template
   d) Unauthorized users from accessing the template

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Implement the Brewbase Node.js service template as described in this lesson. Run it in your local Backstage portal and create a service called `test-service`. Verify: repository created in Forgejo, CI passes, entity visible in Backstage catalog. Write down the exact steps you took and any friction you encountered.
2. Extend the template with two additional parameters: (a) a toggle for "needs database" (shows a Crossplane database request YAML in the generated output if true), (b) a service tier (`standard` or `high-availability` — different HPA min replicas in the Helm values). Validate that both parameters work with a dry-run.
3. Research the security implications of Backstage software templates. The scaffolder runs with the Backstage backend's permissions. What could go wrong if a malicious template is registered (by a developer with catalog write access)? How should the platform team restrict who can register templates? What is the minimum Backstage version that added template permissions?

## 13. Lesson summary

The Backstage scaffolder is the engine of the golden path: a form-based UI backed by step-by-step actions that create repositories, generate files from skeletons, publish to Git, and register catalog entries. Templates use Nunjucks templating in a `skeleton/` directory, with parameter values injected at run time. Custom actions extend the scaffolder for Brewbase-specific steps. Test templates with dry-run before publishing; add regression tests in CI. The key output: a production-ready repository and a catalog entry, created in 15 minutes without understanding the underlying infrastructure.

## 14. Further learning

- [Backstage software templates](https://backstage.io/docs/features/software-templates/) — official reference
- [Built-in scaffolder actions](https://backstage.io/docs/features/software-templates/builtin-actions) — complete action list
- [Custom scaffolder actions](https://backstage.io/docs/features/software-templates/writing-custom-actions) — authoring guide
- [Nunjucks templating](https://mozilla.github.io/nunjucks/templating.html) — template language reference
