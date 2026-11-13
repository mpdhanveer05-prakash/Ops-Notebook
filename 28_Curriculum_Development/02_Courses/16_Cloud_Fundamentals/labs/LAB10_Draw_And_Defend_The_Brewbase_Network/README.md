# C16-LAB10 Draw and defend the Brewbase network

> Lesson: [C16-L10 Connecting networks, private service access, DNS and load balancing](../../lessons/L10_Connecting_Networks_Private_Service_Access_DNS_And_Load_Balancing.md) · Tier: `local` · Cost: free · About 120 minutes · Status: draft

## Objective

Design the production network for Brewbase on paper: two zones, three tiers, a private database, private access to an object store, a public load balancer and DNS. Draw it as a Mermaid flowchart, explain every path in one page, and make the diagram pass the review checklist (no public database, no overlapping CIDRs, egress path defined, DNS defined, object store only via a private endpoint, load balancer fed from the internet, two zones).

## Environment and cost

Any machine with a text editor, Bash and Python 3. Free. No cloud account. A Mermaid preview is helpful (VS Code extension, or paste into any Mermaid live editor), but the checker does not need one.

## Prerequisites

C16-L10 read; C16-LAB08 (your CIDR plan for prod is the starting point). C04-L18 (DNS) and C04-L25 (load balancing) as refreshers.

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Bash, Python 3 | any current | `review_diagram.py` uses only the standard library |
| Mermaid | any renderer supporting `flowchart` | optional preview |

## What you will build (sketch)

```text
~/c16-lab10/
  brewbase-network.mmd    your diagram (Mermaid flowchart)
  explanation.md          one page: "## Path ..." sections
  review_diagram.py       the checklist
```

## Steps

### Step 1: set up

```bash
cd ~/c16-labs/LAB10_Draw_And_Defend_The_Brewbase_Network     # wherever the lab folder is
bash setup.sh
bash check.sh        # expected: FAIL lines (the starter diagram is nearly empty)
```

### Step 2: list what must exist before you draw

Write the component list: customers, public DNS zone, internet gateway, VPC (with CIDR), public load balancer, web tier, orders-api tier, PostgreSQL, NAT gateway, private endpoint, object store, private DNS zone. Decide which are inside the VPC, which subnet each lives in and which zone.

### Step 3: draw the network

Edit `brewbase-network.mmd`. Conventions the checker relies on:

- Put the CIDR in the label of each subnet subgraph, for example `Private app subnet a 10.30.16.0/22`. The VPC subgraph label contains the word `VPC`.
- Name zones `Zone a` and `Zone b`.
- An arrow means "opens connections to". Draw replies implicitly; do not draw reply arrows.
- Use the words `NAT`, `Internet gateway`, `endpoint`, `load balancer`, `DNS` (public and private), `PostgreSQL`, and `Object store` in labels so the checker (and your reviewers) can find them.

Keep to the plan from LAB08: use `10.30.0.0/16` for production and stay out of `192.168.0.0/16` and `10.0.0.0/16` (the pretend office ranges).

### Step 4: write the path explanations

In `explanation.md` write one `## Path ...` section for each of at least five paths: customer to web; web to orders-api; orders-api to PostgreSQL; orders-api to the object store; orders-api to the internet; an operator to a host. Each section is 25 or more words and answers: which route, which firewall rule, which DNS name, what fails if it is removed.

### Step 5: review

```bash
bash check.sh
```

Expected on success (eight `PASS` lines):

```text
PASS database is not public and has no direct internet connection
PASS 7 CIDRs, no overlaps, none inside the on-premises ranges
PASS egress path defined: private subnets -> NAT -> internet gateway
PASS DNS defined: public and private zones
PASS object store is reached only through a private endpoint
PASS public load balancer is fed from the internet
PASS 2 zones drawn
PASS explanation has 6 path sections of 25+ words
```

The number of CIDRs and paths in your output will differ. Then ask a classmate (or yourself, a day later) to find one weakness the checker cannot see: a single NAT gateway shared by both zones, a load balancer in only one zone, a missing egress filter.

### Step 6: defend it

Write three sentences answering: why is there no public IP on any private instance, why does the object store traffic not pass through the NAT gateway, and which single failure takes the whole shop down.

## Validation

`check.sh` runs `review_diagram.py`. It reads node and subgraph labels and arrows, validates every CIDR, rejects overlaps (a subnet inside the VPC is allowed), and counts `## Path` sections. It cannot judge design quality, so a person should still read the explanation.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL invalid CIDR` | host bits set (for example 10.30.1.5/24) | use the network address (10.30.1.0/24) |
| `FAIL ... overlaps` | two subnets share addresses, or a subnet is outside a VPC-labelled subgraph | recompute with `ipcalc` or the LAB08 plan |
| `FAIL no load balancer receiving an arrow from the internet` | the arrow starts from a node whose label has no `internet`, `customers` or `users` | rename the customers node |
| Mermaid preview shows an error | a label contains parentheses or a colon without quotes | wrap every label in double quotes |
| checker misses a node | node syntax it does not know | use `ID["label"]`, `ID(["label"])` or `ID[("label")]` |

## Cleanup

```bash
bash cleanup.sh        # removes ~/c16-lab10; copy your diagram out first
```

## Stretch goals

1. Add a hub VPC for shared services and peer it with prod; draw why spoke-to-spoke traffic needs the hub.
2. Add a site-to-site VPN to the office (192.168.0.0/16) and show which route table entries it adds.
3. Replace the single load balancer with a global layer-7 front end and a regional layer-4 load balancer; say which paths change.
