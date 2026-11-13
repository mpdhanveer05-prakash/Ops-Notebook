# C16-LAB27: The Brewbase cloud architecture package

**Lesson:** C16-L27 Choosing a provider and the Brewbase capstone design · **Time:** about 180 minutes · **Cost:** Free (no account, no network, no paid service) · **Automation:** full (the checker verifies consistency; design quality is judged against the course rubric)

## Objective

Produce a vendor-neutral architecture package for Brewbase production: three diagrams, a CIDR plan, an identity model, an availability calculation, a DR plan, a monitoring plan, a cost estimate, a well-architected review, a provider-mapping table and a first-cloud choice. Success means `bash check.sh` prints only `PASS` lines, and a reviewer who reads the package against the rubric in section 5 of the lesson finds no unexplained decision.

## Environment and cost

- **Needs:** Bash (Linux, macOS, or Git Bash on Windows), Python 3.9 or newer, a text editor. Optionally a Mermaid preview (many editors have one) to check your diagrams render.
- **Cost:** none. You do not create any cloud resource. The cost estimate uses invented "Examplecloud" prices from `C16-LAB24` (`../LAB24_Price_Two_Brewbase_Architectures_In_Three_Calculators/files/`), or the real calculator of one provider if you prefer; real prices change, so never copy a number into a business case without re-checking the provider's page.
- **Honesty note:** the component availabilities in the reference package are exercise assumptions, not provider SLAs.

## Prerequisites

Lessons C16-L01 to C16-L26. In particular: CIDR planning (L06 to L10), identity and policies (L16 to L18), observability (L19), autoscaling and HA (L20, L21), DR (L22), pricing (L24) and the review method (L26).

## Steps

```bash
export C16_LAB27_DIR="$HOME/c16-lab27"    # optional; this is the default
bash setup.sh
cd "$HOME/c16-lab27"
```

Expected: `Workspace ready in ... Read brief.md, then complete the files in .../package`. The workspace has `brief.md` (requirements) and starter files with only their header rows.

### 1. Read the brief and list your decisions

Read `brief.md`. Write five sentences in a scratch file: your main design decision for network, identity, availability, DR and cost. You will defend them in step 9.

### 2. Network: `cidr_plan.csv` and the Network diagram

Plan one VPC-style network (for example `10.20.0.0/16`) with public, app and data subnets in at least two zones. Every subnet must lie inside the VPC range and no two subnets may overlap. Draw the **Network** diagram in `architecture.md` (Mermaid).

### 3. Application and Data flow diagrams

In the same `architecture.md` add two more Mermaid diagrams under headings that contain the words **Application** and **Data flow**: which components exist (web, orders-api, inventory-api, worker, PostgreSQL, cache, queue) and how an order travels from the customer to the database and the queue.

### 4. Identity: `identity.csv`

Columns `principal,type,role,permissions,mfa`. Include human roles with `mfa=yes`, workload identities with narrow permissions (no wildcard, no admin), and one break-glass account with a note on how it is protected and monitored.

### 5. Availability: `availability.json`

List the components in the request path with an availability figure and a number of copies. Compute the composite: multiply the availability of each component, where a component with `n` independent copies contributes `1 - (1 - a)^n`. Downtime per month is `(1 - composite) * 730 * 60` minutes. State the target (99.9 percent) and whether you meet it. The checker recomputes your numbers.

### 6. DR plan: `dr_plan.json`

Choose a strategy for the loss of the whole region (RTO 4 hours, RPO 1 hour). The backup interval must not exceed the RPO, your restore-time estimate must not exceed the RTO, and the restore must be tested at least quarterly.

### 7. Monitoring and cost: `monitoring.csv`, `cost_estimate.csv`

At least six alerts that cover availability, errors, latency, disk, backup age and cost, each with an owner and a runbook. The cost file needs one provider only, a `total` row equal to the sum, and the often-forgotten items: NAT, load balancer, public IP, backups or snapshots, logs and cross-zone traffic.

### 8. Review and mapping: `review.csv`, `provider_mapping.csv`, `provider_choice.md`

Review your own design against all six pillars (at least eight findings, each with an owner and an action). Map at least ten building blocks to services in AWS, Azure and Google Cloud, taken from each provider's current documentation. Write at least 80 words for the first-cloud choice: career goal, employer type, region, trade-offs, and what would change your mind.

### 9. Check, then defend

```bash
bash check.sh
```

Every line must start with `PASS`. At the start (before you edit anything) it prints `FAIL` lines; that is expected. When it passes, explain your five decisions from step 1 to a colleague or write them as five short architecture decision records.

If you are stuck, run `bash solution.sh` in a *separate* workspace (`C16_LAB27_DIR=$HOME/c16-lab27-ref bash setup.sh && C16_LAB27_DIR=$HOME/c16-lab27-ref bash solution.sh`) and compare. Do not copy it; the reference is one valid answer, not the only one.

## Validation

```bash
bash check.sh
```

It verifies: all files exist with the right columns; the Network, Application and Data flow diagrams are present; subnets lie inside the VPC and do not overlap, across at least two zones; no wildcard or admin workload permissions and MFA for humans; the composite availability and monthly downtime recomputed from your components; the RTO and RPO relationships; at least six alerts covering the required signals; the cost total equals the sum and the hidden costs are present; all six pillars reviewed; at least ten mapped building blocks with a service name for all three providers; and a first-cloud choice of 80 words or more. It cannot judge whether your design is good; that is the reviewer's job.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL composite ... does not match recomputed` | Rounded number or wrong formula | Recompute with `python3 -c`: multiply `1-(1-a)**n` per component |
| `FAIL subnet ... outside the VPC` or `overlaps` | CIDR arithmetic slip | Write each range as first and last address; `python3 -c "import ipaddress"` can test containment and overlap |
| `FAIL no workspace` | `setup.sh` not run, or a different `C16_LAB27_DIR` | Export the same variable for every script |
| `python3: command not found` on Windows | Interpreter has another name | `PYTHON=python bash check.sh` |
| Mermaid diagram does not render | Syntax slip | Paste it into a Mermaid preview and fix the first error it names |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

Removes the workspace directory. Nothing else was created. Keep a copy of your package if you want it for C16-SV1 or for C17, C18 or C19.

## Stretch goals

1. Redo the availability calculation with figures taken from the current SLA page of one real provider, and write down where the SLA's definition of "downtime" differs from yours.
2. Add a third diagram variant for a second region and cost the warm-standby option; decide with an ADR whether the 4-hour RTO justifies it.
3. Translate the package's network and policies into the target provider's names (see C17, C18 or C19) and list which parts have no one-to-one equivalent.
