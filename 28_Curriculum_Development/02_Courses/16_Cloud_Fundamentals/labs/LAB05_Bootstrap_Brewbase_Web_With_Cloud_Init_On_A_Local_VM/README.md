# C16-LAB05 Bootstrap Brewbase web with cloud-init on a local VM

> Lesson: [C16-L05 Cloud virtual machines and cloud-init bootstrapping](../../lessons/L05_Cloud_Virtual_Machines_And_Cloud_Init_Bootstrapping.md) · Tier: `local-vm` · Cost: free · About 120 minutes · Status: draft · Automation: partial

## Objective

Complete a cloud-init user-data file that, on first boot, creates a non-root user with your key, installs NGINX, writes the Brewbase page and a server block, removes the default site and opens only port 80 in the host firewall. Validate it offline, launch it on a local VM, and fetch the page from outside the VM. Also practise token-based metadata access against a local mock, and write short sizing and billing notes.

## Environment and cost

Free. **No cloud account, no secrets, no paid service.** The scripted part needs Bash, Python 3 with PyYAML (`pip install pyyaml` if missing), `curl` and `ssh-keygen`; Git Bash on Windows is enough. The live part (Step 6) needs Multipass (Linux, macOS or Windows; on Windows with Hyper-V or VirtualBox; check the current installation guide) or any hypervisor that can boot an Ubuntu Server 24.04 cloud image with a NoCloud seed, and about 1 GB of free memory.

**Why `partial`:** CI runners cannot start a VM. Steps 1 to 5 and 7 are scripted and checked by `check.sh`; Step 6 is manual and optional for the check (use `LIVE=1 VM_IP=...` to include it). The authors did not run Step 6 (no Multipass on the authoring machine); the commands follow the Multipass documentation and should be treated as unverified until you run them.

## Prerequisites

C16-L05 read; Linux command line (C02); a text editor.

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Bash, curl, ssh-keygen | any current | Git Bash works on Windows |
| Python + PyYAML | 3.10+ | `validate_userdata.py`, `mock_imds.py` |
| Multipass | current release | optional live step: `multipass launch 24.04 --cloud-init FILE` |
| cloud-init | version in the Ubuntu 24.04 image | optional `cloud-init schema --config-file` inside the VM |

## What you will build (sketch)

```text
~/c16-lab05/
  user-data.yaml      <- you complete it (starts with six TODO gaps)
  id_lab / id_lab.pub <- throwaway SSH key pair (lab only)
  validate_userdata.py, mock_imds.py
  notes.md            <- you write it
```

## Steps

### Step 1: create the starting state

```bash
cd ~/c16-labs/LAB05_Bootstrap_Brewbase_Web_With_Cloud_Init_On_A_Local_VM    # wherever the lab folder is
bash setup.sh
bash check.sh
```

Expected last lines of `setup.sh`: `Lab folder ready: .../c16-lab05`. `check.sh` must show several `FAIL` lines now (the starter has gaps) and exit non-zero.

### Step 2: read the starter

Open `~/c16-lab05/user-data.yaml`. Find the six `TODO` comments. Before editing, predict from the starter which checks fail.

### Step 3: complete the file

Fill each TODO using lesson section 4.5. Remember: lock the password (`lock_passwd: true`), list `nginx` under `packages:`, write `/etc/nginx/conf.d/brewbase.conf` with `listen 80 default_server;` and `listen [::]:80 default_server;`, quote the permissions, remove `sites-enabled/default`, `ufw allow 80/tcp` **before** `ufw --force enable`, then `systemctl enable --now nginx` and a restart. Delete the `echo` line if you like.

### Step 4: validate offline

```bash
python3 ~/c16-lab05/validate_userdata.py ~/c16-lab05/user-data.yaml ~/c16-lab05/id_lab.pub
```

Expected: twelve `PASS` lines (first line, YAML, user, key, nginx package, page, server block, quoted permissions, default site, firewall, nginx enabled, no secrets). If cloud-init is installed on your machine (for example inside the VM from Step 6), also run `cloud-init schema --config-file ~/c16-lab05/user-data.yaml`; expected `Valid schema ...`.

### Step 5: practise token-based metadata (mock)

```bash
python3 ~/c16-lab05/mock_imds.py &
curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:8169/latest/meta-data/instance-id        # expected 401
TOKEN=$(curl -s -X PUT http://127.0.0.1:8169/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://127.0.0.1:8169/latest/meta-data/instance-id   # expected i-0mockmockmock0001
kill %1
```

This is a mock, not a cloud. Write one sentence in `notes.md` under `## Metadata`: why does the first request fail and how does the second protect against a simple SSRF?

### Step 6: launch a local VM (manual, optional for `check.sh`)

```bash
multipass launch 24.04 --name brewbase-web --cpus 1 --memory 1G --disk 8G --cloud-init ~/c16-lab05/user-data.yaml
multipass exec brewbase-web -- cloud-init status --wait
multipass info brewbase-web | grep -i ipv4
curl -s http://IP_ADDRESS/ | grep Brewbase
```

Expected: `status: done`, an IPv4 address, and your page. If `cloud-init status` says `error`, read `multipass exec brewbase-web -- sudo cat /var/log/cloud-init-output.log` (method from C16-L07). No Multipass? Boot any Ubuntu 24.04 cloud image with your file as NoCloud user-data and run the same `curl` from the host.

Look inside:

```bash
multipass exec brewbase-web -- sudo ufw status      # 80/tcp ALLOW only
multipass exec brewbase-web -- ss -ltn              # nginx on 0.0.0.0:80 and [::]:80
```

### Step 7: write the notes

Create `~/c16-lab05/notes.md` with three headings, `## Sizing`, `## Billing` and `## Metadata`. Sizing: compute the CPU the `web` VM needs for 200 requests per second at 0.5 ms each and choose a size class with a reason. Billing: say what bills when the VM is running, stopped and deleted (compute, disk, public address).

## Validation

```bash
bash check.sh                          # scripted checks
LIVE=1 VM_IP=192.0.2.10 bash check.sh  # also fetches the page from the running VM (use your VM address)
```

It runs the validator (12 checks), the mock-metadata test (plain GET gives 401; token flow gives the instance id) and checks that `notes.md` has the three headings. Every line must be `PASS`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `ModuleNotFoundError: yaml` | PyYAML missing | `pip install pyyaml` |
| Validator says `not valid YAML (line N, column M)` | indentation or a tab | fix the line it names; use spaces |
| `FAIL permissions must be quoted strings` | `0644` without quotes | write `"0644"` |
| Page not served on the VM, `status: done` | nginx bound to loopback, default site still enabled, or `ufw` blocks port 80 | C16-L07 method: `ss -ltn`, `ls /etc/nginx/sites-enabled`, `sudo ufw status` |
| Multipass cannot reach the VM address (Windows) | hypervisor network setting | check the Multipass documentation for your driver |
| `Address already in use` for the mock | an old mock is running | `pkill -f mock_imds.py` or set `MOCK_PORT=8170` |

## Cleanup

```bash
bash cleanup.sh
multipass list      # brewbase-web must be gone (if you used Multipass)
```

## Stretch goals

1. Add `ssh_pwauth: false` and a `timezone`, then validate again.
2. Run `cloud-init schema --config-file` with a deliberate error (an unknown key under `users`) and read the message.
3. Change the VM to 2 vCPUs and compare `cloud-init status --long` boot times (`cloud-init analyze show` is available in the image).
4. Reuse this same file in C16-LAB12 on a real cloud VM; note what you have to add for SSH (a rule for port 22 in both firewalls) or use the provider's session tool and add nothing.
