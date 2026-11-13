# C16-LAB07 Fix a VM whose bootstrap failed

> Lesson: [C16-L07 Troubleshooting: the VM that never came up](../../lessons/L07_Troubleshooting_The_VM_That_Never_Came_Up.md) · Tier: `local-vm` · Cost: free · About 90 minutes · Status: draft · Starts from a broken environment

## Objective

You are handed the `user-data` file for a new Brewbase web VM. The VM booted, but the Brewbase page does not load. Using the console output and cloud-init evidence, find three injected faults (invalid YAML indentation, a wrong SSH key, a service bound to loopback only), fix them, show that the corrected file passes the validator (and, optionally, that a real local VM serves the page), and write an incident note.

## Environment and cost

Free. The scripted part needs only Bash, Python 3 with PyYAML (preinstalled on Ubuntu 24.04 because cloud-init depends on it; elsewhere `pip install pyyaml`) and `ssh-keygen`. The optional live part needs Multipass (or any Ubuntu 24.04 VM that can take a NoCloud seed) and about 1 GB RAM free. Nothing here uses a cloud account.

## Prerequisites

C16-L07 read; C16-L05 (cloud-init modules, first-boot flow). Comfort with SSH and `curl` from C01/C02.

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Bash, ssh-keygen | any current | Git Bash works on Windows |
| Python + PyYAML | 3.10+ | used by `validate_userdata.py` |
| Multipass | current release (optional) | `multipass launch 24.04 --cloud-init FILE` |
| cloud-init | the version inside the Ubuntu 24.04 image (optional `cloud-init schema --config-file`) | not needed for the scripted part |

## What you will build (sketch)

```text
~/c16-lab07/
  user-data.yaml        <- the file you repair (starts broken)
  id_lab / id_lab.pub   <- throwaway SSH key pair created by setup.sh
  logs/console-excerpt.log   <- illustrative console output of the failed boot
  validate_userdata.py  <- offline checker, mirrors what the logs tell you
  incident-note.md      <- you write this
```

The sample log is written by the course authors to look like a failed first boot. It was not captured from a real VM, and real cloud-init wording varies between versions.

## Steps

### Step 1: create the broken starting state

```bash
cd ~/c16-labs/LAB07_Fix_A_VM_Whose_Bootstrap_Failed     # wherever the lab folder lives
bash setup.sh
```

Expected output:

```text
Lab folder ready: /home/you/c16-lab07
Symptom: the Brewbase page on the new VM does not load. Start with logs/console-excerpt.log.
```

Run `bash check.sh`. It must **fail** now (that proves the faults exist).

### Step 2: triage from the symptom

Write down, before opening any file: is the VM unreachable, reachable with no service, or serving the wrong content? Then read `logs/console-excerpt.log`. Find the one `WARNING` line and what it says about the user-data. Question to answer: if cloud-init cannot parse user-data, which of your other settings took effect?

### Step 3: fix fault 1 (YAML) and re-validate

```bash
cd ~/c16-lab07
python3 validate_userdata.py user-data.yaml id_lab.pub
```

Expected (first run):

```text
PASS first line is #cloud-config
FAIL user-data is not valid YAML (line 23, column 4): cloud-init would ignore the whole file
```

Open `user-data.yaml` near line 23, align `content:` with `path:` and `defer:` in the same list item, and run the validator again. Faults 2 and 3 now appear, because they were hidden behind the parse error.

### Step 4: fix faults 2 and 3

- Fault 2: the key under `users` must be the line printed by `cut -d' ' -f1,2 id_lab.pub`. Replace the wrong key (its comment says `wrong-key-from-an-old-laptop`).
- Fault 3: the `listen` directive in the nginx server block must bind to all addresses (`listen 80 default_server;` plus `listen [::]:80 default_server;`). Explain to yourself why `127.0.0.1` works from inside the VM and fails from outside.

### Step 5: write the incident note

Create `incident-note.md` with four second-level headings, `## Symptom`, `## Cause`, `## Fix`, `## Prevention`, each with at least two sentences.

### Step 6: validate

```bash
bash ~/c16-labs/LAB07_Fix_A_VM_Whose_Bootstrap_Failed/check.sh
```

Expected: every line `PASS` and exit status 0.

### Step 7 (optional, real VM): launch it and test from outside

```bash
multipass launch 24.04 --name brewbase-web --cloud-init ~/c16-lab07/user-data.yaml
multipass exec brewbase-web -- cloud-init status --long
VM_IP=$(multipass info brewbase-web --format csv | tail -1 | cut -d, -f3)
curl -s http://$VM_IP/ | head -3
```

Expected: `status: done` and HTML containing `Brewbase`. Then `LIVE=1 VM_IP=$VM_IP bash check.sh`. Note: Multipass injects its own access key, so `multipass exec` works even when your `brewops` key is wrong; to practise the wrong-key symptom you would try `ssh -i ~/c16-lab07/id_lab brewops@$VM_IP`. This step was not run by the authors.

## Validation

`check.sh` runs `validate_userdata.py` (header, YAML parse, key match, nginx not loopback-only, page file, package list) and checks the incident note has the four headings. With `LIVE=1 VM_IP=...` it also curls the VM.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Python was not found` | Windows Store alias for `python3` | `PYTHON=python bash check.sh` |
| `ModuleNotFoundError: yaml` | PyYAML not installed | `pip install pyyaml` |
| validator still reports key FAIL | you pasted the comment or the private key | use only `type base64` from `id_lab.pub` (the comment is optional) |
| Multipass launch hangs | hypervisor not enabled or no network | `multipass list`, restart the Multipass service, check virtualisation is on |

## Cleanup

```bash
bash cleanup.sh                               # removes ~/c16-lab07
multipass delete brewbase-web --purge         # only if you ran step 7
```

## Stretch goals

1. Add a fourth fault of your own (a typo in a package name) and extend the validator to catch it.
2. Run `cloud-init schema --config-file user-data.yaml` inside an Ubuntu 24.04 VM and compare its findings with the validator's.
3. Make the VM's first boot fail on purpose with a full disk (tiny `--disk`) and note where that shows up.
