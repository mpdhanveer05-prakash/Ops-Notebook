# Brewbase prod deployment (provider-neutral)

```mermaid
flowchart LR
    C[Customers] -->|443 and 80| LB[Load balancer]
    ADMIN[Admins] -->|22| BAST[Bastion]
    LB --> API[orders-api, inventory-api]
    API --> DB[(PostgreSQL)]
    API --> CACHE[(Cache)]
    W[worker] --> DB
    API --> OBJ[(Buckets: menu-images, backups, logs)]
    CI[CI pipeline] -->|long-lived key| API
```

Nightly job: `pg_dump` runs on the worker host and uploads to `brewbase-backups`.
