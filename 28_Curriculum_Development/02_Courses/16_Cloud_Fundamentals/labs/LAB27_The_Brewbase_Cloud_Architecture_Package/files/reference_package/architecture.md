# Brewbase production architecture (vendor-neutral)

Region: one primary region with two availability zones (zone-a, zone-b); disaster recovery copy in a second region. Network 10.20.0.0/16 (see `cidr_plan.csv`).

## Network diagram

```mermaid
flowchart TB
    Internet((Internet)) --> DNS[DNS]
    DNS --> LB["Load balancer<br/>public subnets a and b"]
    subgraph Zone_A["zone-a"]
        PA["public-a 10.20.0.0/24"]
        AA["app-a 10.20.10.0/24<br/>app VM"]
        DA["data-a 10.20.20.0/24<br/>database primary"]
        NA["NAT gateway a"]
    end
    subgraph Zone_B["zone-b"]
        PB["public-b 10.20.1.0/24"]
        AB["app-b 10.20.11.0/24<br/>app VM"]
        DB["data-b 10.20.21.0/24<br/>database standby"]
        NB["NAT gateway b"]
    end
    LB --> PA
    LB --> PB
    PA --> AA
    PB --> AB
    AA --> DA
    AB --> DA
    DA -. replication .-> DB
    AA --> NA
    AB --> NB
```

## Application diagram

```mermaid
flowchart LR
    Customer --> Web["web (NGINX, static React)"]
    Web --> Orders["orders-api"]
    Orders --> PG[("PostgreSQL managed")]
    Orders --> Q[["queue (order-processing)"]]
    Q --> Worker
    Worker --> Inv["inventory-api"]
    Inv --> PG
    Orders --> Cache[("cache")]
```

## Data flow diagram

```mermaid
sequenceDiagram
    participant C as Customer
    participant L as Load balancer
    participant O as orders-api
    participant D as Database
    participant Q as Queue
    participant W as Worker
    participant I as inventory-api
    C->>L: POST /orders (HTTPS)
    L->>O: forward (private)
    O->>D: write order PENDING
    O->>Q: publish order.placed
    O-->>C: 201 Created
    Q->>W: deliver event
    W->>I: reserve stock
    W->>D: set CONFIRMED or REJECTED
    D-->>D: replicate to standby; backup to second region every hour
```
