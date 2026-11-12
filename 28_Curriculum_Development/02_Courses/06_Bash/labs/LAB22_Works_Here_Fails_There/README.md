# C06-LAB22 Works here, fails there

> Lesson: [C06-L22 Shipping an automation toolkit](../../lessons/L22_Shipping_An_Automation_Toolkit.md) · Tier: `local-vm` · Cost: free · About 90 minutes · Status: draft · **Broken start**

## Objective

`brewbase-ops` 0.9.0 bundles `bb-logs`, `check-orders`, `bb-nightly-summary`, `bb-report-json`, `bb-config`, `switch-release` and the nightly timer units, with `make lint test install`. It passes on its author's laptop. Installed from a fresh clone on a clean Ubuntu VM and on rocky1, it fails. Fix the causes **in the toolkit, not on the machines**, and release 1.0.0. Success: `make install test` passes on both clean machines from a fresh clone.

## Environment and cost

ubu1 for the work; a throwaway Ubuntu Server 24.04 VM (Multipass `multipass launch 24.04 --name clean1`, or a VM clone) and rocky1 as clean machines. Free. About 90 minutes. `setup.sh` installs `make`, `git`, `curl`, `jq` and `mawk` on ubu1 if missing (with `sudo`). `files/cleanroom.sh` simulates a clean machine on ubu1 in seconds; `check.sh` uses it, and it is what CI runs.

## Prerequisites

C06-L22 read; C06-LAB21 (bats); Git basics.

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| GNU make | 4.3 | Ubuntu 24.04 |
| jq | 1.7 | used by `bb-report-json` |
| mawk / gawk | 1.3.4 / 5.1 | Ubuntu's / Rocky's default `awk` |
| bats-core, bats-support, bats-assert | 1.11.1, 0.3.0, 2.1.0 | pinned tags |

## What you will build (sketch)

```text
~/c06-lab22/brewbase-ops   (Git repository, tag v0.9.0)
  bin/ lib/ etc/ tests/ systemd/ Makefile README.md CHANGELOG.md DEPENDENCIES
fixed and released as v1.0.0:
  fresh clone -> make install PREFIX=... -> make test -> tests against the installed copy: all pass
```

## Steps

### Step 1: set up and see it "work here"

```bash
cd ~/c06-labs/LAB22_Works_Here_Fails_There
bash setup.sh
cd ~/c06-lab22/brewbase-ops
cat README.md Makefile DEPENDENCIES
```

### Step 2: fail there

```bash
bash ~/c06-labs/LAB22_Works_Here_Fails_There/files/cleanroom.sh ~/c06-lab22/brewbase-ops
```

The first failure is that `make test` finds no bats. Then, on a real clean VM:

```bash
# on clean1 (fresh Ubuntu 24.04) and on rocky1
sudo apt-get install -y make git curl     # rocky1: sudo dnf install -y make git
git clone <your ubu1 repository, e.g. ssh://admin@ubu1/home/admin/c06-lab22/brewbase-ops> brewbase-ops
cd brewbase-ops && make install test
```

Write down every failure, with the machine and the first error line.

### Step 3: diagnose each failure

For each one ask: what does this rely on that is not in the repository, or not declared? Expect five causes: a dependency, a path, a sed syntax, an awk feature, the test tools. Some appear only on Ubuntu (which awk is the default there?).

### Step 4: fix the causes in the toolkit

Keep each fix in the repository: declare and check dependencies (`DEPENDENCIES`, `need_cmd`), resolve configuration relative to the install with an environment override, choose GNU sed syntax **and** declare supported platforms in the README, rewrite the awk in POSIX awk, and make `make test` fetch pinned bats. Run the clean-room script after each fix.

### Step 5: release 1.0.0

```bash
git add -A && git commit -m "Make brewbase-ops work on clean machines; release 1.0.0"
git tag -a v1.0.0 -m "brewbase-ops 1.0.0"
```

Add a `## 1.0.0` CHANGELOG entry and bump any `-V` output you changed.

### Step 6: prove it on the clean machines

From a **fresh** clone of v1.0.0 on clean1 and rocky1: `make install test`, then `BB_TEST_BIN=~/.local/bin tests/test_helper/bats-core/bin/bats tests/` to test the installed copy, then `make uninstall`.

## Validation

```bash
bash check.sh
```

It checks the committed code for each cause (no `/home/` path, no gawk-only awk functions, no `sed -i ''`, jq declared and checked with `need_cmd`, supported platforms in the README, a v1.x tag and CHANGELOG entry, nothing uncommitted), then runs `files/cleanroom.sh` on a fresh clone. Right after `setup.sh` it fails, as a broken-start lab should.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| cleanroom: `make: command not found` | make not installed on ubu1 | rerun `setup.sh` or `sudo apt-get install make` |
| cleanroom: `git clone` of bats fails | No network to github.com | Vendor `tests/test_helper/` into the repository instead |
| A fix works in your clone, not in cleanroom | Not committed | `git status`; commit |
| Tests pass in the repository, fail installed | A path resolved from the current directory | Resolve from `BASH_SOURCE` with `readlink -f` |
| rocky1: `jq` not found | Not installed; it is in AppStream | `sudo dnf install jq` (documented in the README) |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
multipass delete --purge clean1      # if you used Multipass
```

## Stretch goals

- Add a CI workflow (C11 preview) that runs `make lint test` and `files/cleanroom.sh`-style checks in `ubuntu:24.04` and `rockylinux:9` containers.
- Make `switch-release` portable to macOS with a temp-file-and-`mv` edit and test it in a BSD environment.
- Rewrite `bb-report-json` in Python (C05) and keep its bats test unchanged as the contract.
