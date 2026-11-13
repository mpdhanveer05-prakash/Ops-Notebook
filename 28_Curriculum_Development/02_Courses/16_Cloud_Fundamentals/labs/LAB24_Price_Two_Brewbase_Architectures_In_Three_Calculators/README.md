# C16-LAB24 Price two Brewbase architectures in three calculators

> Lesson: [C16-L24 How cloud pricing works](../../lessons/L24_How_Cloud_Pricing_Works.md) · Tier: `browser` · Cost: **free** · About 2 hours · Automation: manual · Status: draft

## Objective

Estimate the monthly cost of two Brewbase designs (a single VM, and a two-zone design) in the AWS, Azure and Google Cloud pricing calculators for one region each, list the top three cost drivers and compute the cost per 1,000 orders. You finish with six estimates, written assumptions and a short note on why the numbers differ.

## Environment and cost

A web browser. The three calculators are public and do not require an account to build an estimate. **Cost: none.** **Do not create any cloud resource in this lab**; you are only pricing. If a calculator or link ever asks for a payment card to continue an estimate, stop: you do not need one.

## Prerequisites

Lesson C16-L24 read (section 5 and 7 especially). Optional: Python 3.9+ for the arithmetic helper.

## Tools and versions

| Tool | Notes |
|---|---|
| AWS Pricing Calculator | Web page; no account needed to build an estimate (check current behaviour) |
| Azure pricing calculator | Web page; no sign-in needed to build an estimate |
| Google Cloud Pricing Calculator | Web page; no sign-in needed to build an estimate |
| `files/estimate.py` | Optional; recorded with CPython 3.13.17. Contains no real prices |

Search the provider names plus "pricing calculator" to reach the official pages. Calculator interfaces change often; if a screen differs from the description below, follow the intent (service, region, size, quantity).

## What you will build

A folder or document containing: `assumptions.md` (region, OS, sizes, hours, traffic), six estimates (2 designs x 3 providers) with the total and a screenshot or share link for each, `drivers.md` (top three cost drivers per estimate) and `note.md` (why numbers differ, cost per 1,000 orders, what is omitted).

## The two designs

Common assumptions: Linux, on-demand, 730 hours per month, one region per provider (choose the same geography, for example the nearest region to you, and write it down), **150,000 orders per month**, 100 GB egress to the internet.

**Design A, single VM.** One VM with about 2 vCPU and 8 GB memory; one 60 GB SSD disk; 30 GB of snapshots; one public IPv4 address; 50 GB of object storage for backups; 10 GB of logs ingested and kept for a month.

**Design B, two zones.** Two VMs of the same size, one in each zone; 2 x 30 GB disks; 30 GB snapshots; one application load balancer processing 100 GB; two public IPv4 addresses for the load balancer (or the provider's equivalent); two NAT gateways (one per zone) processing 60 GB in total; a managed PostgreSQL instance of about 2 vCPU and 8 GB with a standby in the second zone and 50 GB storage; 200 GB of cross-zone traffic; 50 GB object storage for backups; 40 GB of logs.

## Steps

### Step 1: write the meter list first

Copy the two designs into `assumptions.md` and add, for each line, the pricing dimension (time, capacity, requests, GB-months, data transfer, fixed fee). Decide and record: region per provider, operating system, disk type, and that you are using on-demand pricing.

### Step 2: sanity-check the arithmetic with the helper (optional)

```bash
cd files
python3 estimate.py prices_examplecloud.json design_single_vm.json --orders 150000
python3 estimate.py prices_examplecloud.json design_two_zone.json --orders 150000
```

Expected: totals `61.75` and `388.20`, and `0.41` and `2.59` per 1,000 orders. These use invented Examplecloud prices; they prove the method, not any provider's cost. To reuse the helper with real numbers, copy `prices_examplecloud.json` to `prices_<provider>.json` and replace each unit price with what the calculator shows (the file contains units like per hour, per GB-month and per GB).

### Step 3: price Design A in all three calculators

For each provider: add one VM (about 2 vCPU, 8 GB), one block disk, snapshots, a public IPv4 address (if there is a separate place for it), object storage, egress and logging. Save the total, the date, the region and the size name you chose. Do not mix regions.

### Step 4: price Design B in all three calculators

Add the same items plus: load balancer (fixed and data processed), NAT gateways (hours and GB), managed database with standby and storage, cross-zone data, extra VM and addresses. If a meter has no place in a calculator, write "not modelled: <reason>" in `assumptions.md`; do not enter zero silently.

### Step 5: top three cost drivers and unit cost

For each of the six estimates write the three largest line items with their share of the total. Compute cost per 1,000 orders as `total / 150 `. Record the formula.

### Step 6: explain the differences

In `note.md` (about half a page) explain why the six totals differ: sizes, disk types, whether egress free allowances were applied, how each provider prices load balancers and NAT, and which meters you could not model. Do not conclude that one provider is "cheaper" from a single design and a single region; say what your evidence does and does not show.

## Expected results

- Design B costs several times more than Design A in every provider, and the gap comes mainly from the managed database, the second VM and fixed hourly fees (load balancer, NAT gateways).
- Your top-three lists differ between providers, but the database and compute appear in all.
- Cost per 1,000 orders is higher for Design B at this traffic level.

Exact totals depend on the date, region and the provider's current prices; **do not copy numbers from this lab, take them from the calculators today**.

## Validation

There is no script because the data comes from live calculators. Self-check against this list:

1. Six estimates exist, each with region, date, VM size name and total.
2. Every meter in the design list is either modelled or marked "not modelled" with a reason.
3. Each estimate has its top three drivers and their shares add up to less than or equal to 100 percent.
4. Cost per 1,000 orders is computed for all six estimates.
5. `note.md` names at least three reasons the totals differ and one thing the estimates omit.

If you used `estimate.py` for real prices, its total should match the calculator within about 5 percent; a larger gap means you missed a meter.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| The calculator has no obvious place for a NAT gateway or public IPv4 | The meter lives under networking or VPC services | Search the service list for "NAT", "IP", "networking"; otherwise record "not modelled" |
| Totals look far too low | Egress, NAT data, logs or snapshots left at zero | Re-read the design list line by line |
| Two providers show different VM sizes for 2 vCPU / 8 GB | Naming and shapes differ | Match vCPU and memory, note the exact names |
| Calculator asks you to sign in | Some features (saving, sharing) may require a login | Use screenshots instead; do not enter payment details |
| Prices shown in another currency | Regional defaults | Switch to USD to compare, or convert consistently |

## Cleanup

Nothing was created in any cloud account. Delete any saved estimate or share links you do not need, and remove local files if you wish. **Cost warning:** never carry on from this lab by creating real resources without a budget alert (see C16-L25 and the free-tier notes in the lesson).

## Stretch goals

- Add a third scenario to each estimate: a one-year commitment for the VM and database, and note the break-even in months.
- Price Design A with a cheaper arm-based VM size if available, and note the compatibility cost (container images must support the architecture).
- Move the region to one in a different geography and record how much the total changes.
