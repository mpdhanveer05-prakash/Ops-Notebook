# C16-LAB06 Same API, two runtimes, one decision record

> Lesson: [C16-L06 Choosing a compute model for each Brewbase component](../../lessons/L06_Choosing_A_Compute_Model_For_Each_Brewbase_Component.md) · Tier: `local-containers` · Cost: free · About 105 minutes · Status: draft · Automation: partial

## Objective

Run the same small API as a plain process and as a container, measure the start time and the memory of each, and write an architecture decision record (ADR) that assigns a compute model to every Brewbase component, citing your measurements.

## Environment and cost

Free. No cloud account, no secrets, no paid service. Needs Bash, Python 3.10 or newer and `curl`. The container half needs Docker (Docker Engine, Docker Desktop or a compatible engine such as Podman with a `docker` alias). The authors did **not** have Docker available: the Python process measurement and the ADR check were run, the Docker commands were not, so treat them as unverified until you run them.

**Why `partial`:** CI and many machines have no Docker, and the ADR is a written judgement that a script can only check for structure.

## Prerequisites

C16-L06 read (sections 4 and 5); C16-LAB05 helpful but not required. The "VM process" in this lab is a process on your own machine or on the LAB05 VM; run the lab inside the LAB05 VM to be closest to a cloud VM.

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Python | 3.10+ | runs the stand-in API and the measuring tools; standard library only |
| Docker | any current | optional; builds from `python:3.12-slim` |
| curl, Bash | any | tests |

## What you will build (sketch)

```text
~/c16-lab06/
  orders_api.py        stand-in for the Node.js orders-api (/healthz, /readyz, /orders)
  Dockerfile           the same API as a container image
  measure.py, measure_container.sh   the two measurements
  measurements.csv     runtime,start_seconds,memory_mb   <- you produce it
  adr.md               the decision record               <- you write it
```

## Steps

### Step 1: set up

```bash
cd ~/c16-labs/LAB06_Same_API_Two_Runtimes_One_Decision_Record     # wherever the lab folder is
bash setup.sh
bash check.sh        # must FAIL now: no measurements, ADR full of TODO
```

### Step 2: try the API

```bash
cd ~/c16-lab06
python3 orders_api.py &
curl -s http://127.0.0.1:3000/readyz       # 503 for the first 0.5 s, then {"status": "ready"}
curl -s -X POST http://127.0.0.1:3000/orders -d '{"item":"latte"}'
kill %1
```

Expected: `{"id": 1, "status": "PENDING", "item": "latte"}` for the POST.

### Step 3: measure it as a process

```bash
python3 measure.py process measurements.csv
```

Expected: `recorded process: start N s, memory M MB -> ...`. Run it three times (delete the CSV between runs or keep the rows) and note the spread.

### Step 4: measure it as a container (needs Docker)

```bash
bash measure_container.sh measurements.csv
```

Expected: `recorded container: start N s, memory M MB -> ...`. No Docker? Write one line in the ADR saying the container was not measured and why, and reason from the lesson (an image pull and container start add time; the container's memory includes the interpreter plus a small overhead).

### Step 5: compare

Look at `measurements.csv`. Write down in your ADR context: which started faster, which used less memory, and one reason for each difference. Remember these are laptop numbers: they compare the runtimes and prove nothing about production.

### Step 6: write the ADR

Open `adr.md`. Replace every TODO. Fill the table with one compute model for each of the seven components (`web`, `orders-api`, `inventory-api`, `worker`, `postgres`, `cache`, `queue`). Begin each model cell with one of: `vm`, `container`, `managed kubernetes`, `function`, `managed service`. Include at least two rejected alternatives and the consequences, including who patches and who is paged.

### Step 7: validate

```bash
bash check.sh
```

Expected: all `PASS` lines (a `SKIP` for the container row is fine without Docker), exit status 0.

## Validation

`check.sh` runs `check_adr.py`. It checks: a numeric process measurement exists; the four ADR headings exist; each of the seven components has a model in the table; the ADR mentions scaling, cost and operational burden; the ADR cites a number with `s` or `MB`. It does not judge whether your decisions are good.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `did not become ready within 30 s` | port 3000 busy | stop the other program or `PORT=3010 python3 measure.py process measurements.csv` |
| memory is `n/a` | no `/proc`, `ps` or `tasklist` | read the figure yourself and use `python3 measure.py record process SECONDS MB measurements.csv` |
| `Python was not found` (Windows Store shortcut) | `python3` is a stub | use `PYTHON=python bash check.sh` |
| container numbers look odd | Docker Desktop runs containers in a VM; the first run pulls an image | run twice and use the second run |
| `check.sh` says a component lacks a model | the model cell does not start with a model name | start the cell with `container`, `managed service`, etc. |

## Cleanup

```bash
bash cleanup.sh        # removes ~/c16-lab06, the container and the local image if Docker was used
docker ps -a | grep c16-lab06 || echo "container gone"
```

## Stretch goals

1. Add a CPU limit to the container (`docker run --cpus 0.5`) and measure how start time changes.
2. Make the stand-in start slowly (`READY_DELAY=5`) and explain what that does to scale-to-zero cold start.
3. Add a nightly report component to the ADR and place it with the decision tree.
