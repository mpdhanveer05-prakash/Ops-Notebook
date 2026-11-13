---
id: C16-L07
course: C16
module: C16-M2
title: "Troubleshooting: the VM that never came up"
level: intermediate
type: hands-on
estimated_minutes: 90
prerequisites: [C16-L05]
environment: local-vm
cost: "Free"
tools: ["Bash, Python 3 with PyYAML and ssh-keygen (the scripted part of the lab runs on any of Linux, macOS or Windows Git Bash)", "Multipass or any Ubuntu 24.04 VM that accepts a cloud-init file (optional live step)", "cloud-init as shipped in the Ubuntu 24.04 image (optional: cloud-init schema, cloud-init status)"]
diagrams: []
labs: [C16-LAB07]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Troubleshooting: the VM that never came up

## 1. Lesson introduction

You launch the Brewbase web VM exactly as you did in C16-L05: one cloud-init file, one command. The provider says the VM is `running`. Your browser says the page is not there. You cannot log in either: the key you used last week is refused. Nothing is obviously broken, and there is no monitor to look at, no keyboard to press, no screen showing a boot error.

This is the most common first experience of cloud work, and it is a troubleshooting problem, not a knowledge problem. A virtual machine that "never came up" has usually come up as far as the hypervisor is concerned: the CPU is executing, the disk is attached, an address was assigned. What failed is one of the later steps: reading your configuration, creating your user, installing your packages, starting your service, or letting traffic reach it. Each step leaves evidence, and each failure has a recognisable symptom. The skill is to read the symptom first, pick the right evidence source, and avoid the classic mistake of changing three things at once and not knowing which one helped.

In this lesson you learn a **symptom-first triage** for VMs that fail to start serving. You meet the cloud replacements for a monitor and keyboard (the serial console and boot diagnostics), you learn where cloud-init writes its logs and what its status words mean, and you practise on a Brewbase user-data file that contains three planted faults. You finish by writing an **incident note**, the short document format used across this curriculum.

**The problem this lesson solves:** a VM exists and is billed, but the service does not answer, and you need a method that finds the cause in minutes without logging in, guessing, or rebuilding blindly.

## 2. Prerequisites

- C16-L05 completed: you can write a cloud-init user-data file with `users`, `packages`, `write_files` and `runcmd`, and you know the four boot stages at a high level.
- Basic Linux skills from C02: reading logs with `less`, `tail` and `journalctl`, using `curl`, and the difference between a service that is stopped and one that is listening on the wrong address.
- A text editor, Bash, and Python 3 with PyYAML. The scripted lab runs without any cloud account and without a hypervisor.

**Self-check.** Try these before reading on.

1. In which cloud-init stage can your `runcmd` entries run, and why can they not run earlier? (Answer: in the final stage, after the network is up and packages are installed.)
2. What does `curl: (7) Failed to connect ... Connection refused` tell you that `Connection timed out` does not? (Answer: a refusal means a host answered with a reset, so packets arrive and nothing is listening, or a firewall is configured to reject; a timeout means packets are silently dropped or never arrive.)
3. Why is a public key, but not a private key, safe to place in user-data? (Answer: user-data is readable by anyone who can see the VM configuration, and a public key only lets others check signatures; it grants no access by itself.)

## 3. Learning objectives

After this lesson you will be able to:

1. Diagnose a failed first boot from serial-console and cloud-init logs without SSH access.
2. Distinguish image, user-data, key and firewall faults by their symptoms.
3. Fix the faults and write a short incident note with symptom, cause, fix and prevention.

**How you will know:** you can take the lab's starting file, name all three faults from evidence alone, explain which of them hid the others, and produce an incident note that another engineer could use six months later.

## 4. Conceptual explanation

### 4.1 Three symptoms, three layers

Start from what you observe from the outside, because it narrows the search before you open a single log. There are three useful classes.

| Class | What you see | What it means | Where to look |
|---|---|---|---|
| **Unreachable** | SSH and HTTP both time out; the VM may not answer ping | The packets are not getting to the guest, or the guest never configured its network | Cloud firewall, route, public address, then the console for a boot or network failure |
| **Reachable, no service** | Ping or SSH works (or you get "connection refused" on the web port) but the web page does not load | The guest is up; your software is not installed, not running, or not listening where you think | cloud-init status and logs, `systemctl status`, `ss -ltn` |
| **Service, wrong content** | The page loads but shows a default welcome page, an error, or the wrong site | Your configuration did not apply, or a default overrode it | The configuration files the service actually loaded, cloud-init's record of what it wrote |

The classes are ordered by how much of the stack works. "Unreachable" is the most basic failure; "wrong content" means nearly everything is right. Always ask the question "what is the furthest thing that does work?" and look one step beyond it.

### 4.2 The cloud has no monitor: the serial console

On your own hardware, when a machine will not boot you look at the screen. A cloud VM has no screen that you can walk up to, but providers offer the same information in two forms:

- **Console output (boot log)**: the text the VM wrote to its virtual serial port, stored by the provider and readable without any network connection to the VM. Cloud-init and the kernel both write there. In the providers' tooling it appears as boot diagnostics or console output (for example `aws ec2 get-console-output`, `az vm boot-diagnostics get-boot-log`, `gcloud compute instances get-serial-port-output`; check current documentation for exact commands and for what must be enabled first).
- **Interactive serial console**: a text login on the same serial port, available on request, which works even when the guest has no working network. Providers gate it behind explicit enabling and permissions because it bypasses the network firewall. Treat it as an emergency tool.

For a local VM (Multipass, VirtualBox, Hyper-V) the equivalent is the hypervisor's console window or log file. The lesson's lab ships a sample console excerpt so that you can practise reading one without any VM.

Console output is the first evidence source because it needs nothing from the guest to be healthy: not the network, not SSH, not your user.

### 4.3 cloud-init in one paragraph, and its status words

cloud-init runs the first-boot configuration in stages: an early stage before the network exists (`init-local`), a stage that fetches the instance data and writes the first files (`init`), a `config` stage for most modules, and a `final` stage that installs packages and runs your commands. User-data is the file you supply; **meta-data** is information the platform provides about the instance; **vendor-data** is configuration the provider or image maker adds. Cloud-init merges them and then runs modules in order.

The command `cloud-init status --long` summarises the result. Recent versions report `status: done` when every module succeeded, `status: error` when something failed hard, and a middle state (`degraded` in current releases) when the boot finished but one or more modules reported recoverable errors. The exact words and exit codes have changed between versions, so read the `--help` of the version you run rather than memorising them. The principle is stable: "done" does not by itself prove your service works, and "error" or "degraded" tells you there is a log line explaining why.

### 4.4 One broken file can hide everything else

cloud-init parses the user-data as YAML. If the YAML is invalid, cloud-init cannot read any of it. It records a warning and carries on with the defaults, so the VM boots, gets a login prompt, has no web server and has none of your users. This is why a single misplaced space can look like three problems at once (no package, no user, no service), and why the first question about any user-data fault is: **did it parse?** In the lab you will see this directly: the validator reports the YAML error and stops, because nothing after it can be judged until the file parses.

This also explains the order in which faults appear. After you fix the parse error, the next faults show up, because they were present all along but had no way to act. Fix one layer, re-test, read the next symptom.

### 4.5 The incident note

An **incident note** is a short written record of a failure, written for the next person, who might be you. This curriculum uses four headings:

- **Symptom:** what was observed, in the observer's words, with times and exact messages.
- **Cause:** what was actually wrong, found from evidence, including why it was hard to see.
- **Fix:** what was changed, precisely enough to repeat.
- **Prevention:** what would have caught it earlier or made it impossible: a test, a review rule, a monitoring check, a change to the process.

It is not a blame document. The cause section describes a system, and the prevention section is where the learning pays off. You will write one at the end of the lab and again in C16-L11.

## 5. Architecture and working principles

### 5.1 The first-boot timeline and where each step leaves evidence

| Step | What happens | Evidence if it fails |
|---|---|---|
| 1. Platform starts the VM | Hypervisor attaches the boot disk, network interface and a metadata source | Provider status checks fail; console shows firmware or kernel errors; "no bootable device" |
| 2. Kernel and init | Linux boots, `systemd` starts services | Console: kernel panic, `emergency mode`, file system errors |
| 3. cloud-init `init-local` and `init` | Reads instance data, brings up networking, fetches user-data, writes the first files, creates the default user and applies SSH keys | `/var/log/cloud-init.log` warnings, `Failed loading yaml blob`; console shows `Cloud-init ... running 'init'` lines and a network table (`ci-info`) |
| 4. cloud-init `config` and `final` | Runs modules: users, `write_files`, package installs, `runcmd` | `/var/log/cloud-init-output.log` holds the output of apt and your commands; failed package installs and non-zero command exits are recorded here |
| 5. Services start | `nginx` (or your service) starts, bound to an address and port | `systemctl status nginx`, `journalctl -u nginx`, `ss -ltn` |
| 6. Traffic arrives | Cloud firewall, route, public address, host firewall, then the listening socket | Timeouts or refusals as seen from the client; flow logs in a real cloud |

The two log files you will use most:

```text
/var/log/cloud-init.log          cloud-init's own log: stages, module results, warnings about the config itself
/var/log/cloud-init-output.log   everything the commands wrote: apt output, runcmd scripts, final message
```

Status and result files live under `/run/cloud-init/` (for example `status.json` and `result.json`), which is what `cloud-init status` reads. They sit in a volatile directory, so they are present for the current boot and are rebuilt on the next one.

### 5.2 Why each fault gives the symptom it does

**Invalid user-data YAML.** The parser fails, so no module runs with your settings. Symptom: VM reachable at the network level, no web server, no custom user. Evidence: one `WARNING` in the cloud-init log that names the line and column. In the lab the console excerpt shows it. Fix: correct the indentation. Prevention: lint the file before launch (`cloud-init schema --config-file FILE` on a machine with cloud-init installed, or any YAML linter, plus a review).

**Wrong default username or key.** Images define a default account (for example `ubuntu` on Ubuntu images; other distributions differ, and on some clouds the account is the one you name at creation). SSH with the wrong username fails even with a correct key. A key that does not match the private key you present fails with `Permission denied (publickey)`. Symptom: SSH reaches the host (you see a banner or a permission error, not a timeout) but authentication fails. Evidence: `ssh -v` shows which keys were offered and refused; on the VM side the authentication log (`/var/log/auth.log`) shows `Invalid user` or `Failed publickey`. Fix: use the right username, or put the correct public key in user-data or in the provider's key setting. Prevention: one documented username per image, and one source of truth for keys.

**A service that binds only to localhost.** The service runs, `curl localhost` on the VM works, and nothing outside can connect. Symptom: remote `curl` gets "Connection refused" (nothing listening on the external address) even though the firewall is open. Evidence: `ss -ltn` shows `127.0.0.1:80` instead of `0.0.0.0:80` and `[::]:80`. Fix: change the `listen` address in the service configuration and reload. Prevention: always test from outside the VM, not from inside it.

**Image built for the wrong CPU architecture.** Most providers refuse to start an image on an instance family of a different CPU architecture (x86-64 versus Arm), so the common form of this fault is an API error at launch. The quieter form is a program, container image or downloaded binary built for the other architecture: it fails at start with `exec format error`. Symptom: the service unit fails immediately. Evidence: `journalctl -u SERVICE` and `uname -m` on the VM. Fix: use the matching build. Prevention: name the architecture in the image or artifact name and check it in the pipeline.

**Full disk on first boot.** A very small root disk, or a user-data that downloads large files, fills the file system, and `apt` fails with `No space left on device`. Symptom: packages missing, services absent, odd failures anywhere. Evidence: `df -h` and `df -i`; the output log shows the write errors. Fix: larger disk, smaller downloads. Prevention: size the disk for the image plus packages plus logs, and monitor free space.

**Package mirror unreachable.** In a private subnet without outbound access (no NAT), `apt` cannot reach the mirror, so `package_update` and `packages` fail. Symptom: the VM boots, packages are missing, the output log shows `Temporary failure resolving` or connection timeouts to a mirror. Evidence: `/var/log/cloud-init-output.log`, `curl -I https://archive.ubuntu.com` from the VM. Fix: restore egress (route to NAT, or use a mirror reachable privately). Prevention: decide the package source when you design the network (C16-L08).

**Host firewall versus cloud firewall.** Two firewalls guard the VM and either can block you. The cloud firewall (security group, network security group, VPC firewall rule) sits outside the guest; the host firewall (`ufw`, `nftables`, `firewalld`) runs inside it. Test from the outside with a TCP connect (`nc -vz IP 80`). If it times out, suspect the cloud firewall, a route or a host DROP rule; if it is refused, the packet reached a host that answered with a reset. From inside the VM, `curl http://localhost` proves the service works and says nothing about either firewall. Ubuntu cloud images normally ship with `ufw` disabled, so a host-firewall fault usually means you or your configuration enabled it.

### 5.3 The triage procedure

1. **Write down the symptom** in one sentence and classify it (unreachable, reachable no service, service wrong content).
2. **Check the platform view**: is the VM running, do the provider's status checks pass, does it have an address?
3. **Read the console output** (no network needed). Look for the cloud-init banner, the network table, warnings and the last line.
4. **Test from outside** with the smallest possible tool: `nc -vz`, `curl -v`, `ssh -v`. Note timeout versus refused versus authentication failure.
5. **Get inside if you can** (SSH, a session tool or the serial console) and read `cloud-init status --long`, the two logs, `systemctl status`, `ss -ltn`.
6. **Change one thing**, re-test, note the new symptom. Repeat.
7. **Write the incident note** while the details are fresh.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named organisations.

- **The tab that ate the deployment.** A team copies a cloud-init block from a wiki page into a pull request. The page converted spaces to a tab character in one line. The VM boots and nobody can log in. The console excerpt shows one parser warning. They fix it in two minutes, then add a pipeline step that runs a YAML check and the cloud-init schema check on every user-data file.
- **Works on my VM.** An engineer tests an NGINX configuration by running `curl localhost` on the VM and sees the page. Customers cannot connect. The server block says `listen 127.0.0.1:80`, left over from a debugging session. After this, the team's acceptance test always runs from a second machine.
- **The key that belonged to a laptop.** A VM is created from a template that contains the public key of an engineer who has left. SSH asks for a key nobody holds. The recovery uses the provider's console or a rebuild, and the lasting fix is to take keys from a central source rather than copying them into templates.
- **No way out.** A new private subnet has a route table without a default route. VMs boot, but `apt` cannot reach the mirror, so no packages install and the application never starts. The symptom looks like an application problem; the evidence is in the output log. The lesson recorded in the incident note: network design decisions (egress) belong in the checklist for any new subnet.

## 7. Technical demonstration

All commands in this section work on any machine with Bash and Python 3 unless marked otherwise. The outputs marked "recorded" were produced by running the lab scripts on the author's machine (Windows Git Bash, CPython 3.13); the outputs marked "illustrative" are hand-written examples of what Ubuntu 24.04 shows and were not captured from a real VM.

### 7.1 Start from the symptom, read the console

The lab's `setup.sh` copies `logs/console-excerpt.log`, a sample of what a VM's console shows after a failed first boot. Find the interesting lines:

```bash
grep -n "WARNING\|ERROR\|Traceback" ~/c16-lab07/logs/console-excerpt.log
```

Illustrative output:

```text
8:[   11.482210] cloud-init[701]: 2026-11-13 09:02:11,481 - util.py[WARNING]: Failed loading yaml blob. Invalid format at line 23 column 4: "while parsing a block collection
```

One warning, from the cloud-init stage named `init`, saying the user-data blob could not be loaded as YAML at line 23. The last two console lines show a normal login prompt, which is why the VM "looks fine".

### 7.2 Check the file the same way a parser would

Run the lab validator on the file that was passed to the VM (recorded output):

```bash
python3 ~/c16-lab07/validate_userdata.py ~/c16-lab07/user-data.yaml ~/c16-lab07/id_lab.pub
```

```text
PASS first line is #cloud-config
FAIL user-data is not valid YAML (line 23, column 4): cloud-init would ignore the whole file
```

Open line 23 and its neighbours:

```yaml
  - path: /etc/nginx/conf.d/brewbase.conf
    defer: true
   content: |
      server {
```

`path:` and `defer:` start at column 5 but `content:` starts at column 4. In YAML, keys of the same mapping must line up, so the parser stops. Re-align `content:` with the other keys and run the validator again. Recorded output after only that fix:

```text
PASS first line is #cloud-config
PASS user-data parses as YAML
FAIL user brewops does not authorise the key in id_lab.pub (wrong or missing key)
FAIL nginx listen directive(s) ['127.0.0.1:80 default_server'] bind only to loopback: nothing outside the VM can connect
PASS Brewbase page is written to /var/www/brewbase/index.html
PASS nginx is in packages
```

The two failures were always there. They became visible only after the parse error was fixed.

### 7.3 On a real VM: the same questions in cloud-init's own tools (Ubuntu 24.04, illustrative)

```bash
cloud-init status --long          # overall result and any recoverable errors
sudo cloud-init schema --system   # checks the user-data the VM received against the schema (check --help for your version)
sudo grep -n "WARNING\|ERROR" /var/log/cloud-init.log | tail
sudo tail -40 /var/log/cloud-init-output.log
ss -ltn                           # which addresses and ports are listening
```

On a machine where you only have the file, `cloud-init schema --config-file user-data.yaml` performs the same check before launch if cloud-init is installed (it is inside every Ubuntu cloud image, so a quick `multipass launch` or a container with cloud-init works as a lint environment). Expect output that either says the file is valid or lists the first problems; wording varies by version.

### 7.4 Prove the listening address problem from outside

```bash
nc -vz VM_IP 80        # from another machine: refused or timeout
ssh VM_IP 'ss -ltn | grep :80'   # on the VM: shows 127.0.0.1:80, not 0.0.0.0:80
```

A listener on `127.0.0.1:80` accepts connections only from the VM itself. Changing the directive to `listen 80;` binds the wildcard address, and `listen [::]:80;` adds IPv6.

## 8. Hands-on lab

**Lab C16-LAB07: Fix a VM whose bootstrap failed** (about 90 minutes, `partial` automation: the scripted part needs no VM; the optional live step uses Multipass). It starts from a broken environment.

You receive the user-data of a Brewbase web VM that "does not serve the page". `setup.sh` creates your working folder with the broken file, a throwaway SSH key pair, the sample console log and the offline validator. You then:

1. Classify the symptom and read the console excerpt (section 7.1).
2. Find and fix the YAML fault; rerun the validator.
3. Find and fix the wrong-key fault and the loopback-only listen fault.
4. Write `incident-note.md` with four headings.
5. Run `bash check.sh` (it fails at the start and passes at the end) and, optionally, launch a real local VM from the corrected file.

Full instructions, expected output and cleanup are in `labs/LAB07_Fix_A_VM_Whose_Bootstrap_Failed/README.md`. The sample logs are illustrative, written by the course authors; they were not captured from a real VM.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Fixing the first error, declaring victory, and never retesting from outside | Later faults were hidden by the first | After every change, repeat the same external test and read the new symptom |
| Testing only with `curl localhost` on the VM | It bypasses both firewalls and the bind address | Test from a second machine, with the same tool the customer path uses |
| Editing the live VM by hand and not the user-data | The next VM from the template has the same fault | Fix the source (user-data, image, template) and relaunch; hand edits are for diagnosis |
| Re-running the VM creation again and again | Each launch costs time and money and teaches nothing | Read the console and logs first; relaunch only to prove the fixed file |
| Trusting `cloud-init status: done` as proof the site works | Done means modules finished, not that the service listens correctly | Always finish with an application-level test: fetch the page |
| Using tabs in YAML | YAML forbids tab indentation | Configure the editor to show whitespace and use spaces |
| Pasting a private key into user-data | User-data is readable by anyone with view access to the VM configuration, and the instance metadata service serves it to local processes | Only public keys belong there; never put secrets in user-data |
| Skipping the incident note | The next person repeats the investigation | Write it while the details are fresh; four headings, one page |

**Quick reference for SSH symptoms**

| What you see | Meaning |
|---|---|
| `Connection timed out` | packets do not arrive or replies are dropped: cloud firewall, route, address, host firewall DROP |
| `Connection refused` | something answered with a reset: SSH daemon not running or a REJECT rule |
| `Permission denied (publickey)` | the daemon is up and refused your key or username |
| `Host key verification failed` | a different machine now sits on this address (for example a rebuilt VM); remove the old entry from `known_hosts` after checking this is expected |

## 10. Best practices

- **Symptom first, tools second.** Say what you observe in one sentence and classify it before opening anything.
- **Use the evidence order that needs the least from the guest:** console output, then provider status, then network tests, then logs inside the VM.
- **Change one thing at a time** and write down the result.
- **Lint before launch.** Validate every user-data file in CI (YAML check plus the cloud-init schema check) and review changes like code.
- **Test from outside**, including the bind address and both firewalls, as part of every deployment.
- **Keep public keys, usernames and images documented in one place**; do not copy keys into templates by hand.
- **Keep first-boot configuration small.** The more a user-data file does, the more can fail; move long procedures into an image (golden image, C13) or configuration management (C14).
- **Record every incident** in the four-heading format; link prevention items to tickets.
- **Know your provider's console tools before you need them:** enable interactive serial console access deliberately and restrict who may use it.

## 11. Knowledge check

Answers are in `exercises/L07_answers.md`.

1. **Multiple choice.** A new VM shows `running`. SSH to it prints `Connection timed out`, and the console excerpt shows a normal login prompt. Which class of symptom is this and what do you check first? (a) Service wrong content: the web server config. (b) Unreachable: the cloud firewall, route and public address. (c) Reachable no service: `systemctl status nginx`. (d) Key fault: `ssh -v`.
2. **Multiple choice.** Which line in a console log would most directly explain "no packages installed, no custom user, VM otherwise healthy"? (a) `Started Network Manager`. (b) `Failed loading yaml blob. Invalid format at line N column M`. (c) `Reached target Graphical Interface`. (d) `systemd-resolved: Using degraded feature set`.
3. **Conceptual.** Explain why an invalid user-data file can look like three unrelated problems. What do you do about it in what order?
4. **Scenario.** `curl http://localhost` on the VM returns the Brewbase page. From your laptop, `curl http://VM_IP/` returns `Connection refused` while the cloud firewall allows port 80 from anywhere. Name the most likely cause, the single command that proves it, and the fix.
5. **Scenario.** `apt` fails during first boot with `Temporary failure resolving 'archive.ubuntu.com'`. The VM is in a private subnet. Give two possible causes and say which evidence separates them.
6. **Practical.** Write the command that reads the VM's boot log without logging in, for one provider of your choice, and say what must be true for it to work (state where you would check the current syntax).
7. **Conceptual.** What belongs in the Prevention section of an incident note, and what does not? Give one good and one poor example for the loopback-only listener.
8. **Scenario.** `cloud-init status --long` says `status: done`, yet the site does not respond. Does "done" contradict your observation? Explain, and name the next two checks.

## 12. Practical assignment

**Assignment: write the Brewbase "first boot failed" runbook, and prove it on a fault of your own.**

1. Write a one-page runbook `first-boot-runbook.md` for the Brewbase operations team that starts from the three symptom classes and, for each, lists the first evidence source, the commands for AWS, Azure or Google Cloud (state which provider you wrote for, and mark each command "check current documentation"), and the usual causes from section 5.
2. Take the fixed `user-data.yaml` from the lab and introduce one new fault of your own that is **not** one of the three in the lab (for example a package name typo, a `runcmd` command that exits non-zero, a wrong `permissions` value, or a second `listen` directive that conflicts). Extend `validate_userdata.py` with a check that detects it, or document how you found it from the logs.
3. Write a second incident note for your own fault.

**Acceptance criteria (testable):**

- The runbook has the three symptom classes, an ordered list of at least five steps, and says where each step's evidence comes from.
- Your new fault is demonstrated: a validator FAIL line, or a log excerpt, that identifies it.
- After the fix the validator passes.
- The incident note has the four headings and its Prevention section names at least two controls (for example lint in CI, review rule, external test).
- No secret or private key appears in any file.

Hints are in `exercises/L07_hints.md`; the reference solution is in `exercises/L07_solution.md`.

## 13. Lesson summary

- A VM "that never came up" has usually booted; what failed is a later step, and every step leaves evidence.
- Classify the symptom first: unreachable, reachable with no service, or service with wrong content.
- The serial console and boot diagnostics are the cloud's monitor and keyboard; they need nothing from the guest.
- Invalid YAML in user-data makes cloud-init ignore the whole file, which hides every other fault until it is fixed.
- Timeout means packets vanish; refused means something answered; permission denied means the service is up and rejected you.
- A service bound to `127.0.0.1` is invisible from outside; test from a second machine.
- Both the cloud firewall and the host firewall can block you; the failure type and the place you test from tell them apart.
- Fix the source, not the instance, and record the incident with symptom, cause, fix and prevention.

## 14. Further learning

Optional. This lesson is complete without these.

- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): the operational excellence pillar discusses runbooks, incident review and learning from failure.
- [Google Cloud Architecture Center](https://docs.cloud.google.com/architecture) (Google Cloud): reliability guidance and troubleshooting patterns for compute workloads.
- [Tech Fundamentals (Adrian Cantrill)](https://learn.cantrill.io/p/tech-fundamentals) (Adrian Cantrill, learn.cantrill.io): free background on networking and operating-system fundamentals that this method relies on.
