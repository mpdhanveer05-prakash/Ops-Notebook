#!/usr/bin/env bash
# C16-LAB02 reference solution: writes a complete matrix.csv and recommendation.md (option C).
set -euo pipefail

LAB_DIR="${LAB_DIR:-$HOME/c16-lab02}"
mkdir -p "$LAB_DIR"

cat > "$LAB_DIR/matrix.csv" <<'EOF'
component,option,model,patches,backs_up,scales,secures_access
web,A,IaaS,customer,customer,customer,customer
web,B,IaaS,customer,customer,customer,customer
web,C,CaaS,shared,customer,provider,customer
orders-api,A,IaaS,customer,customer,customer,customer
orders-api,B,IaaS,customer,customer,customer,customer
orders-api,C,CaaS,shared,customer,provider,customer
inventory-api,A,IaaS,customer,customer,customer,customer
inventory-api,B,IaaS,customer,customer,customer,customer
inventory-api,C,CaaS,shared,customer,provider,customer
worker,A,IaaS,customer,customer,customer,customer
worker,B,IaaS,customer,customer,customer,customer
worker,C,CaaS,shared,customer,provider,customer
postgres,A,IaaS,customer,customer,customer,customer
postgres,B,PaaS,provider,shared,shared,customer
postgres,C,PaaS,provider,shared,shared,customer
cache,A,IaaS,customer,customer,customer,customer
cache,B,IaaS,customer,customer,customer,customer
cache,C,PaaS,provider,shared,shared,customer
queue,A,IaaS,customer,customer,customer,customer
queue,B,IaaS,customer,customer,customer,customer
queue,C,PaaS,provider,shared,shared,customer
EOF

cat > "$LAB_DIR/recommendation.md" <<'EOF'
# Recommendation for Brewbase

I recommend option C: containers on a managed container service, with managed PostgreSQL, cache and
queue. It is the only option that moves the work Brewbase's two-person team cannot do reliably at
07:42 on a Monday, scaling and patching, to the provider, and it keeps the weekend and festival-peak
risk away from one IT manager.

Reasons. First, matrix rows orders-api/C and web/C show scaling as provider-managed (CaaS), where
options A and B leave scaling to the customer; that answers the peak-load goal directly. Second,
postgres/C shows patches as provider and backups as shared, so the database gets patched without an
engineer and backups are a managed feature that we only need to configure and test. Third, queue/C
and cache/C remove two more stateful servers we would otherwise patch and back up by hand,
which helps the "not one person" goal because fewer manual tasks need a specialist.

Main risk and mitigation. The risk is lock-in and unfamiliar limits: RabbitMQ has no identical managed
twin at every provider, and the container platform has request and memory limits. Mitigation: keep the
images and the application configuration provider-neutral, record the leave plan in an architecture
decision record, and load-test against the platform limits before the festival promotion.

Shared items need owners. The restore of postgres from backup is tested every quarter by the on-call
engineer and the date recorded; building loss is covered by restoring into another zone or region in
a drill twice a year; scaling rules are load-tested at six times the afternoon order rate.

## What does not change whichever option we pick

Data classification stays ours: order records with customer phone numbers are personal data and must
be handled more strictly than the menu. Access policy stays ours: baristas, finance and the on-call
engineer need different permissions on the orders data. Identity stays ours: the owner account needs
multi-factor authentication, each service gets its own least-privilege identity, and leavers lose
access the same day. The provider can run the database well, but it cannot decide who should read it.
EOF
echo "Reference solution written to $LAB_DIR"
