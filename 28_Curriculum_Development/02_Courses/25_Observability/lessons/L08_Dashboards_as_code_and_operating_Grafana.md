---
id: C25-L08
title: "Dashboards as code and operating Grafana"
course: C25
module: C25-M3
lesson_number: 8
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 100
---

## 1. Lesson introduction

Grafana dashboards edited through the UI are fragile: they are overwritten by mistakes, lost in migrations, and impossible to review in pull requests. This lesson covers managing Grafana as code: storing dashboards in Git as JSON, deploying them via the provisioning API, generating dashboards programmatically with Grafonnet (Jsonnet), managing Grafana configuration, users, and plugins, and backing up and restoring Grafana state.

## 2. Prerequisites

- C25-L07: Dashboards that answer questions
- C09-L02: Git basics

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Export a Grafana dashboard as JSON and store it in a Git repository
2. Deploy dashboards automatically using Grafana's filesystem provisioning
3. Use Grafana HTTP API to create, update, and query dashboards programmatically
4. Write a Grafonnet dashboard template that generates panel JSON from service definitions
5. Configure Grafana for production: authentication, organisations, and backup

## 4. Conceptual explanation

### Dashboard JSON model

Every Grafana dashboard is a JSON document. The structure:

```json
{
  "uid": "brewbase-overview",
  "title": "Brewbase Overview",
  "tags": ["brewbase", "overview"],
  "time": {"from": "now-1h", "to": "now"},
  "refresh": "30s",
  "variables": [...],
  "annotations": {...},
  "panels": [
    {
      "id": 1,
      "type": "timeseries",
      "title": "Request Rate",
      "gridPos": {"x": 0, "y": 0, "w": 12, "h": 8},
      "datasource": {"type": "prometheus", "uid": "prometheus"},
      "targets": [
        {
          "expr": "sum(rate(http_requests_total{job=\"$job\"}[5m]))",
          "legendFormat": "{{job}}"
        }
      ],
      "fieldConfig": {
        "defaults": {
          "unit": "reqps",
          "thresholds": {
            "steps": [
              {"value": null, "color": "green"},
              {"value": 1000, "color": "orange"},
              {"value": 5000, "color": "red"}
            ]
          }
        }
      }
    }
  ]
}
```

### Filesystem provisioning

Grafana reads dashboard JSON from a configured folder path and syncs to its database. Changes to files are picked up on a configurable interval.

```yaml
# grafana/provisioning/dashboards/default.yaml
apiVersion: 1
providers:
  - name: 'default'
    orgId: 1
    folder: 'Brewbase'
    type: file
    disableDeletion: false
    updateIntervalSeconds: 30
    allowUiUpdates: false
    options:
      path: /var/lib/grafana/dashboards
```

Directory structure:
```
grafana/
  provisioning/
    dashboards/
      default.yaml         # provisioner config
    datasources/
      prometheus.yaml
      loki.yaml
      tempo.yaml
  dashboards/
    brewbase-overview.json
    brewbase-host.json
    brewbase-database.json
```

### Grafana HTTP API

The API allows programmatic dashboard management:

```bash
# Search dashboards
curl -s -u admin:admin http://localhost:3000/api/search?query=brewbase

# Get a specific dashboard by UID
curl -s -u admin:admin http://localhost:3000/api/dashboards/uid/brewbase-overview

# Create or update a dashboard
curl -s -X POST -u admin:admin http://localhost:3000/api/dashboards/db \
  -H "Content-Type: application/json" \
  -d @brewbase-overview.json

# Delete a dashboard
curl -s -X DELETE -u admin:admin http://localhost:3000/api/dashboards/uid/brewbase-overview

# List data sources
curl -s -u admin:admin http://localhost:3000/api/datasources

# Check Grafana health
curl -s http://localhost:3000/api/health
```

### Grafonnet — dashboard generation with Jsonnet

Grafonnet is a Jsonnet library for generating Grafana dashboard JSON. It enables:
- Defining panel templates that generate correct JSON
- Generating dashboards for all services from a service list
- Reusing panel definitions with different queries

```jsonnet
// dashboards/brewbase-overview.jsonnet
local grafana = import 'github.com/grafana/grafonnet/gen/grafonnet-latest/main.libsonnet';
local dashboard = grafana.dashboard;
local prometheus = grafana.query.prometheus;
local timeSeries = grafana.panel.timeSeries;

dashboard.new('Brewbase Overview')
+ dashboard.withUid('brewbase-overview')
+ dashboard.withRefresh('30s')
+ dashboard.time.withFrom('now-1h')
+ dashboard.withPanels([
  timeSeries.new('Request Rate')
  + timeSeries.gridPos.withW(12)
  + timeSeries.gridPos.withH(8)
  + timeSeries.queryOptions.withTargets([
    prometheus.new(
      '$datasource',
      'sum(rate(http_requests_total{job="$job"}[5m]))'
    )
    + prometheus.withLegendFormat('{{job}}'),
  ]),
])
```

```bash
# Generate JSON from Jsonnet
jsonnet -J vendor dashboards/brewbase-overview.jsonnet \
  > grafana/dashboards/brewbase-overview.json
```

### Production Grafana configuration

```ini
# grafana/grafana.ini

[server]
protocol = http
http_port = 3000
domain = grafana.brewbase.internal
root_url = https://grafana.brewbase.internal

[security]
admin_user = admin
admin_password = ${GRAFANA_ADMIN_PASSWORD}
secret_key = ${GRAFANA_SECRET_KEY}
disable_gravatar = true

[auth]
disable_login_form = false

[auth.ldap]
enabled = true
config_file = /etc/grafana/ldap.toml

[users]
allow_sign_up = false
default_theme = dark

[database]
type = postgres
host = postgres:5432
name = grafana
user = grafana
password = ${GRAFANA_DB_PASSWORD}

[log]
mode = console
level = warn

[snapshots]
external_enabled = false
```

### Backup and restore

```bash
# Export all dashboards via API
mkdir -p backups/dashboards
for uid in $(curl -s -u admin:admin http://localhost:3000/api/search | \
    python3 -c "import sys,json; [print(d['uid']) for d in json.load(sys.stdin)]"); do
  curl -s -u admin:admin "http://localhost:3000/api/dashboards/uid/$uid" \
    | python3 -c "import sys,json; d=json.load(sys.stdin); print(json.dumps(d['dashboard'], indent=2))" \
    > "backups/dashboards/$uid.json"
  echo "Exported: $uid"
done

# Import dashboards from backup
for file in backups/dashboards/*.json; do
  dashboard=$(cat "$file")
  curl -s -X POST -u admin:admin http://localhost:3000/api/dashboards/db \
    -H "Content-Type: application/json" \
    -d "{\"dashboard\": $dashboard, \"overwrite\": true, \"folderId\": 0}"
done
```

## 5. Architecture and working principles

```mermaid
graph TD
    GIT["Git repository\n(dashboard JSON/Jsonnet)"]
    CI["CI/CD pipeline\n(jsonnet compile + validate)"]
    PROV["Grafana provisioning\n(filesystem sync)"]
    GRAFANA["Grafana\n(dashboard store)"]
    API["Grafana HTTP API\n(CRUD operations)"]

    GIT -->|"merge to main"| CI
    CI -->|"write JSON files"| PROV
    PROV -->|"file sync"| GRAFANA
    API -->|"programmatic updates"| GRAFANA
    GRAFANA -.->|"export for backup"| GIT

    style GIT fill:#1565c0,color:#fff
    style GRAFANA fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**The overwritten dashboard incident:** A team built a production dashboard through the Grafana UI over several weeks. An engineer accidentally overwrote it while experimenting. There was no version history, no backup, and no way to restore it. The team rebuilt it from scratch. After this incident, they exported all dashboards to Git and enabled filesystem provisioning with `allowUiUpdates: false`. All dashboard changes now go through pull requests.

**The generated dashboards for 30 services:** A platform team managed observability for 30 microservices. Each needed a RED method dashboard. Rather than building 30 dashboards manually, they wrote a Grafonnet template that took a service name as input and generated the full dashboard JSON. When they needed to change a panel query across all 30 dashboards, they changed one line in the template and regenerated all 30. Total change time: 10 minutes instead of 10 hours.

## 7. Technical demonstration

```bash
# 1. Export the Brewbase overview dashboard via API
curl -s -u admin:admin \
  "http://localhost:3000/api/dashboards/uid/brewbase-overview" \
  | python3 -c "
import sys, json
d = json.load(sys.stdin)
# Remove managed fields before saving to Git
del d['dashboard']['id']
del d['dashboard']['version']
print(json.dumps(d['dashboard'], indent=2))
" > grafana/dashboards/brewbase-overview.json

# 2. Commit to Git
git add grafana/dashboards/brewbase-overview.json
git commit -m "Add brewbase-overview dashboard as code"

# 3. Configure Grafana to provision from the dashboards directory
# (Already configured in provisioning/dashboards/default.yaml)
# Grafana picks up the file within updateIntervalSeconds (30s)

# 4. Verify the dashboard was loaded
curl -s -u admin:admin "http://localhost:3000/api/dashboards/uid/brewbase-overview" \
  | python3 -c "import sys,json; d=json.load(sys.stdin); print('loaded:', d['dashboard']['title'])"

# 5. Try to update the dashboard via UI with allowUiUpdates: false
# (Grafana will show a warning: "Cannot save to provisioned dashboard")

# 6. Test a simple Grafonnet pipeline
# Install jsonnet and grafonnet (if available)
# jsonnet -J vendor brewbase-overview.jsonnet > /tmp/generated.json
# diff grafana/dashboards/brewbase-overview.json /tmp/generated.json
```

## 8. Hands-on lab

**Lab C25-LAB08: Manage Grafana dashboards as code**

1. Export the Brewbase RED method dashboard from Lab 07 as JSON using the API. Remove `id` and `version` fields before committing.
2. Create a Git repository (`grafana-dashboards`) and commit the dashboard JSON along with the provisioning YAML files for the Prometheus, Loki (placeholder), and Tempo (placeholder) data sources.
3. Configure Grafana provisioning to read from the `grafana/dashboards` directory with `allowUiUpdates: false`.
4. Modify the dashboard JSON to add a new panel (any), commit, and verify Grafana picks up the change within 30 seconds without a restart.
5. Write a bash script that exports all dashboards to individual JSON files in `backups/dashboards/` and can re-import them with `overwrite: true`.

**Success criteria:**
- Dashboard JSON committed to Git
- Grafana provisioning loads the dashboard from the filesystem
- Change to JSON is reflected in Grafana within 30 seconds
- Backup/restore script successfully round-trips at least one dashboard

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Committing `id` and `version` fields | Import conflicts; dashboard UID collision on new Grafana instance | Always delete `id` and `version` before committing to Git |
| `allowUiUpdates: true` on provisioned dashboards | Engineers edit UI; Git diverges from live; next provisioning sync overwrites edits | Set `allowUiUpdates: false` to enforce Git as single source of truth |
| Storing `admin_password` plainly in `grafana.ini` | Credential exposure | Use `${GRAFANA_ADMIN_PASSWORD}` environment variable substitution |
| No dashboard UIDs set | Grafana assigns random UIDs; importing creates duplicates | Always set `"uid": "stable-name"` in dashboard JSON |
| SQLite database (default) on shared volume | Corruption on container restart; not suitable for HA | Use PostgreSQL for production Grafana |

## 10. Best practices

1. **Never allow UI edits on provisioned dashboards** — set `allowUiUpdates: false`; all changes go through Git pull requests.
2. **Set stable UIDs on all dashboards** — `"uid": "brewbase-overview"` survives re-imports and allows cross-dashboard links to remain stable.
3. **Use PostgreSQL for production Grafana** — the default SQLite is not suitable for HA deployments; Grafana state (users, permissions, alert state) must survive container restarts.
4. **Version dashboards with git tags** — tag the repository when deploying to production so you can roll back to a known dashboard state.
5. **Automate backup on a schedule** — a nightly cron that exports all dashboards to Git provides a recovery point for any accidental deletion or corruption.

## 11. Knowledge check

1. Setting `allowUiUpdates: false` on a provisioned Grafana dashboard means:

   a) Users cannot view the dashboard in the UI
   b) Any edit made to the dashboard through the Grafana UI will not be saved — Grafana displays a warning "Cannot save to provisioned dashboard"; the provisioning system is the sole source of truth; this enforces the practice that all dashboard changes must go through the Git repository and be re-deployed via provisioning; engineers who need to test panel changes should use a development Grafana instance with `allowUiUpdates: true` and export the JSON when satisfied
   c) The dashboard cannot be shared publicly
   d) Dashboard variables are locked and cannot be changed by viewers

2. The Grafana provisioning system syncs dashboard JSON from the filesystem into Grafana's database automatically without:

   a) Any configuration changes
   b) A Grafana restart — the provisioner polls the configured directory at `updateIntervalSeconds` (default 10s) and applies any added, modified, or deleted JSON files; this means deploying a new dashboard requires only copying the JSON file to the directory and waiting for the next poll cycle; CI/CD pipelines can commit JSON files to a git-ops repo that is synced to the filesystem by a sidecar or GitOps operator
   c) Admin credentials
   d) Dashboard UID being set

3. When exporting a dashboard from Grafana to store in Git, you must remove:

   a) All panel configurations
   b) The `id` and `version` fields — `id` is a database auto-increment integer that is specific to the Grafana instance; importing a dashboard with a conflicting `id` creates a duplicate or fails; `version` is a change counter that Grafana manages internally; removing both allows the dashboard to be imported cleanly into any Grafana instance; keep the `uid` field, which is the stable identifier for cross-dashboard links and API calls
   c) The `title` and `tags` fields
   d) Dashboard variables

4. Grafonnet (Jsonnet-based dashboard generation) is valuable for teams managing many services because:

   a) Grafonnet dashboards load faster than hand-written JSON
   b) Grafonnet allows defining panel templates once (a RED row, a USE row, an alert summary panel) and generating correctly formatted dashboard JSON for each service by passing the service name as a parameter; without Grafonnet, each of 30 services would need a hand-maintained JSON file; with Grafonnet, changing the template regenerates all 30 dashboards; this reduces maintenance overhead, eliminates copy-paste errors between dashboards, and ensures all service dashboards remain consistent
   c) Grafonnet is required for Grafana Enterprise
   d) Grafonnet generates dashboards from Prometheus metric names automatically

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using only the Grafana HTTP API (`curl`), write a script that: (a) lists all dashboards; (b) exports each to a JSON file named by UID; (c) removes `id` and `version` from each; (d) writes them to `grafana/dashboards/`. Run the script and verify the output is valid JSON.
2. Research Grafana's service accounts and API tokens. How do they differ from user credentials? For a CI/CD pipeline that deploys dashboards, would you use admin credentials, a user account, or a service account? Write the `curl` command that creates a service account with `Editor` role using the API.
3. The Grafana Operator for Kubernetes (grafana/grafana-operator) manages Grafana dashboards as Kubernetes custom resources. Research the `GrafanaDashboard` CRD. How does it differ from filesystem provisioning? What additional capabilities does it provide for multi-cluster or GitOps workflows? Write a sample `GrafanaDashboard` manifest for the Brewbase overview dashboard.

## 13. Lesson summary

Dashboards stored in Git as JSON are version-controlled, reviewable, and recoverable. Grafana's filesystem provisioning syncs JSON files from a directory into Grafana's database without restarts. `allowUiUpdates: false` enforces Git as the single source of truth. The Grafana HTTP API allows programmatic import, export, and management. Grafonnet generates dashboard JSON from Jsonnet templates, enabling one template to serve many services. For production, Grafana needs PostgreSQL for state storage, environment variables for secrets, and a backup schedule for dashboard export.

## 14. Further learning

- [Grafana provisioning documentation](https://grafana.com/docs/grafana/latest/administration/provisioning/)
- [Grafana HTTP API](https://grafana.com/docs/grafana/latest/developers/http_api/)
- [Grafonnet — Jsonnet library for Grafana](https://grafana.github.io/grafonnet/index.html)
- [Grafana Operator for Kubernetes](https://github.com/grafana/grafana-operator)
