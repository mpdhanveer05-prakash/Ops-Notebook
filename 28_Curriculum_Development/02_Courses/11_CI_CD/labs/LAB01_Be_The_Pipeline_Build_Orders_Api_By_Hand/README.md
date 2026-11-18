# C11-LAB01 Be the pipeline: build orders-api by hand

> Lesson: [C11-L01 Anatomy of a delivery pipeline](../../lessons/L01_Anatomy_Of_A_Delivery_Pipeline.md) · Tier: `local` · Cost: free · About 60 minutes · Status: draft, `make` not yet run (see lab.yaml)

## Objective

Act as the pipeline for the Brewbase `orders-api` stand-in: write a Makefile with `deps`, `lint`, `test`, `build`, `package` and `ci` targets, run it, prove it fails on a planted lint error and on a planted failing test, time every stage, and decide which failure you want to see first. Success: `make ci` exits non-zero in both planted cases, and `timings.md` exists for comparison with later automated runs.

## Environment and cost

Ubuntu 24.04 (VM, WSL2 or native) or Git Bash with GNU make. Needs Node.js 22 or newer, npm, GNU make, Git, Python 3 and access to the npm registry for `npm ci`. No accounts, free.

## Prerequisites

C11-L01 sections 1 to 7 and C10-L06.

## Tools and versions

`node -v`, `npm -v`, `make --version`, `git --version`. The service is a stand-in: a small Node.js HTTP service (ESLint, Prettier, `node:test` with a coverage gate of 80 percent) that plays the role of the real Brewbase `orders-api`.

## What you will build

```text
~/c11-lab01/
  pipeline_model.py              the timing model from the lesson
  brewbase/                      a Git repository
    Makefile                     you write this
    scripts/timings.sh           you write (or adapt) this
    timings.md                   output of timings.sh
    FAILURE_ORDER.md             your reasoning
    orders-api/                  the stand-in service (provided)
```

## Steps

1. `bash setup.sh`, then `cd ~/c11-lab01/brewbase`. Run `git log --oneline` and `ls`.
2. Run the stages once by hand to see them work: `cd orders-api`, then `npm ci`, `npm run lint`, `npm run format:check`, `npm run test:coverage`, `npm run build`, `npm run package`. Return to the repository root.
3. Write `Makefile` at the repository root with the targets from lesson section 7.2. Use real tabs in recipes. Run `make ci`.
   Expected: the five stages run in order and the last lines name a `.tgz` file under `orders-api/dist/`.
4. Plant a lint error: `printf '\nconst plantedUnused = 1;\n' >> orders-api/src/validate.js`. Run `make ci; echo $?`. Expected: ESLint reports `no-unused-vars` and the exit code is non-zero (make prints 2). Restore: `git checkout orders-api/src/validate.js`.
5. Plant a failing test: in `orders-api/test/unit/validate.test.js` change the first assertion to `assert.equal(r.ok, false);`. Run `make ci; echo $?`. Expected: one failing test and a non-zero exit code. Restore with `git checkout`.
6. Write `scripts/timings.sh` that runs `make <stage>` for each stage and prints `| stage | seconds | result |` rows, then run `bash scripts/timings.sh timings.md`. Commit `timings.md`.
7. Run `python3 ../pipeline_model.py`, compare its serial and parallel numbers with your timings and note in `FAILURE_ORDER.md` which failure you would want to see first and why.
8. Run `make -j2 lint test` once and compare the elapsed time with `make lint test`. What does `-j` change, and what must be true for it to be safe?

## Validation

```bash
bash check.sh
```

It runs `make ci` on the clean repository, plants a lint error and then a failing test (restoring both) and requires non-zero exits, requires a green run afterwards, and checks that `timings.md` has the five stage rows and a total and that `FAILURE_ORDER.md` exists. It prints `PASS`/`FAIL` lines.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `*** missing separator. Stop.` | Spaces instead of a tab in a recipe | Re-indent with a tab; check with `cat -A Makefile` |
| `setup: Node.js 22 or newer is required` | Older Node.js on the machine | Install a current LTS (for example from NodeSource or with nvm) |
| `npm ci` fails with a network error | No access to the npm registry | Check proxy settings; try `npm ping` |
| `make: Nothing to be done` for `deps` | The stamp file is newer than `package-lock.json` | Expected; delete `orders-api/node_modules` to force a reinstall |
| `make ci` passes with a planted failing test | Wrong assertion edited, or the test file is not in `test/unit/` | Run `npm run test:coverage` by hand and read its exit code |

## Cleanup

```bash
bash cleanup.sh
```

## Stretch goals

- Add a `clean` target and a `help` target that lists the targets.
- Change `ci` so lint and test run in parallel with `make -j2`, and measure whether it is faster on your machine.
- Add a `version` target that prints `0.1.0+<short SHA>` and use it in `build`.
