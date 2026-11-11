# Browser Practice Strategy

> Decided 2026-11-11 by the project owner: offer practice labs and a real Linux terminal **inside the website**, but **only if they cost nothing and need no management**. Anything that needs payment, servers, accounts or ongoing operation is skipped for now.
> Status: design. Nothing here is built or benchmarked yet. Facts about third-party projects were checked on 2026-11-11 and are marked where they still need confirming.

## 1. Rules

1. **Runs entirely on the learner's device.** The website ships static files; all computation happens in the browser (WebAssembly and JavaScript).
2. **No servers of ours:** no relays, proxies, sandboxes, databases or APIs.
3. **No accounts and no third-party platforms** that we would have to manage (hosted sandbox services, scenario platforms).
4. **Free, permissive licences only.** Nothing that needs a commercial licence for an organisation or for self-hosting.
5. **Progress and check results stay in the browser**, like the rest of the site.
6. **The real lab still exists.** Browser practice never replaces the local lab when the skill needs real tools (systemd, Docker, Kubernetes, cloud, Windows); it gives zero-setup practice beside it.

## 2. What we use and what we rule out

| Option | Verdict | Why |
|---|---|---|
| **v86** (x86 emulator compiled to WebAssembly, `github.com/copy/v86`) | **Use** for the Linux terminal | BSD-2-Clause (`LICENSE`; parts under `LICENSE.MIT`); actively maintained (commits in late October 2026); runs 32-bit Linux; snapshots; files and serial console accessible from JavaScript; chunked disk images for static hosting |
| **xterm.js** | **Use** as the terminal widget | MIT; standard browser terminal (verify current version at build time) |
| **Pyodide** (CPython in WebAssembly) | **Use** for Python practice | MPL-2.0; actively released; many packages (PyYAML, Jinja2, pandas) available in the browser |
| **sql.js** (SQLite in WebAssembly) | **Use** for SQL practice | Permissive licence; *verify* before shipping |
| **JSON/YAML parsers and JSON Schema validators** (e.g. js-yaml or yaml, Ajv) | **Use** for config checkers | MIT/ISC family; *verify* each at build time |
| **actionlint** (CI workflow linter with a WebAssembly build) | **Candidate** for CHK-WORKFLOW | MIT; WebAssembly build exists upstream; *verify* licence and build before relying on it |
| container2wasm | **Not now** | Apache-2.0 but described as experimental; slower; revisit later |
| WebVM / CheerpX | **Ruled out** | Commercial licence needed for organisations and for self-hosting |
| v86 internet access (`wsproxy`, `wisp`, CORS proxy for `fetch`) | **Ruled out** | Each needs a server we would run |
| Hosted sandboxes (our own or third-party) | **Ruled out** | Servers, cost, accounts, abuse handling |
| Docker or Kubernetes inside the browser | **Not feasible** | No practical free in-browser runtime; taught with simulations plus the local lab |

## 3. The seven browser runtimes

The `browser:` field on a lesson in `syllabus.yaml` names one runtime. Source of truth: `_tools/browser_map.py`; catalogue: `03_Practical_Labs/Browser_Practice_Catalogue.md`.

| Runtime | What it is | Lessons |
|---|---|---|
| `linux` | One v86 virtual machine running our own small Alpine Linux image (32-bit), offline | 54 |
| `linux-net` | Two v86 machines in the same page, networked with each other through v86's in-browser network (no internet) | 5 |
| `python` | Pyodide with a preloaded virtual filesystem, sample data and an in-page mock API | 20 |
| `sql` | sql.js with sample databases | 2 |
| `checker` | Instant validators for YAML/JSON, Kubernetes manifests, CI workflows and systemd unit files | 5 |
| `simulation` | Interactive "break the machine" models built by us (six engines, §5) | 41 |
| `drill` | Generated exercises with instant feedback (subnetting, SLOs, DORA, capacity, cost, estimates, number systems) | 21 |

148 of 629 lessons have a browser version: **59 can be completed fully in the browser** and **89 are practice companions** to a local lab.

## 4. The in-browser Linux terminal

### 4.1 What the learner gets

A terminal on the lesson page that boots in seconds from a saved snapshot, already logged in as a normal user with `sudo`, with the lesson's starting files in place. A **Check my work** button runs the lesson's checker and shows pass/fail with hints. **Reset** restores the snapshot. Learners can download their working files.

### 4.2 Image (built by us, reproducibly)

- Base: Alpine Linux x86 (32-bit). v86 doesn't support 64-bit kernels.
- Init: OpenRC (Alpine's default). **systemd is not part of the image**, and whether systemd runs under v86 is unconfirmed, so systemd lessons use the unit-file checker plus the local VM.
- Preinstalled, because the guest has no internet: bash, coreutils, util-linux, findutils, grep/sed/gawk, less, nano and vim, shadow, sudo, acl and attr, procps, psmisc, e2fsprogs, util-linux disk tools, git, python3, jq, yq, curl, openssl, openssh (client and server), nftables, iproute2, tcpdump, cronie or busybox crond, bats, and a small offline package repository for `apk` exercises.
- Course content: starting files per lesson, provided packet captures and logs, check scripts under `/opt/checks/`, fault-injection scripts under `/opt/scenarios/`.
- Kernel options for the v86 9p filesystem (`CONFIG_9P_FS`, `CONFIG_NET_9P_VIRTIO`) so the page can exchange files with the guest.

### 4.3 How checking works

1. The page writes inputs into the guest's shared folder (`create_file`).
2. It sends a check command over the serial console (`serial0_send`).
3. The check script writes `result.json` into the shared folder.
4. The page reads it (`read_file`) and shows the result; nothing leaves the browser.

Fault scenarios work the same way: a scenario script breaks something before the learner starts.

### 4.4 Delivery

- **Snapshots:** we boot and prepare each image once at build time and publish a compressed state file (`save_state`), so learners skip the boot.
- **Chunked images:** disk images are split into fixed-size parts (`use_parts`), which suits static hosts and their per-file size limits. Target: under 150 MB of Linux assets in total, downloaded on demand and cached by the browser.
- **Hosting:** the same static host as the website. Large assets may live in free release storage of the public repository; confirm size limits of the chosen host before launch.

### 4.5 Limits we accept

- 32-bit and emulated, so slower than a real VM. Fine for shell, files, permissions, text processing, Git, Python scripts and small servers; not for heavy builds.
- No internet in the guest; everything is preinstalled or served from the page.
- Alpine is not Ubuntu or Rocky: `apk` instead of `apt`/`dnf`, OpenRC instead of systemd, BusyBox details. Lessons say so and the local lab remains the reference.
- Phones: terminals are awkward on small screens. Drills, checkers and simulations work on mobile; the terminal is best on a laptop.

## 5. Shared engines (built once, used by many lessons)

| Engine | Purpose | Example scenarios | Lessons |
|---|---|---|---|
| SIM-NET | Packets through a small network | Encapsulation, ARP and switching, NAT, TCP handshake, DNS resolution, DHCP, layered diagnosis | C01, C04 |
| SIM-PIPE | Pipelines and releases | Pipeline stages and failures, flow and WIP, branching strategies, blue-green, canary, rollback | C09, C10, C11 |
| SIM-K8S | A Kubernetes cluster model | Control loop, object lifecycle, rolling updates, probes and QoS, Services, RBAC, NetworkPolicy, scheduling, failure diagnosis | C15 |
| SIM-CLOUD | Cloud infrastructure behaviour | Drift and state, stateful vs stateless firewalls, identity policy evaluation, autoscaling, zone failure | C13, C16 |
| SIM-INC | Incidents | Troubleshooting under time pressure, incident roles and communication, security incident tabletop | C21, C22 |
| SIM-DIST | Distributed systems | Partial failure, clocks, Raft, retries and circuit breakers, delivery semantics, tracing | C25, C26 |
| DRILL-* | Generated exercises | NUMBERS, SUBNET, DORA, SLO, CAPACITY, COST, ESTIMATE | Many |
| CHK-* | Validators | YAML (YAML/JSON), K8S (manifest schemas), WORKFLOW (CI YAML), UNIT (systemd units) | C02, C06, C11, C15 |

Simulations are deterministic models written by us, not emulations of real software, and every scenario states what it simplifies.

## 6. What stays outside the browser

Everything that needs real Docker, Kubernetes, systemd, Windows/PowerShell, cloud accounts, SaaS platforms (GitHub, GitLab, Bitbucket, Azure DevOps) or internet access: 456 lessons with a lab have no browser version at all, and the 88 practice companions also keep their local lab. They are still documented on the website with instructions, validation steps and progress tracking.

## 7. Build order (when website work resumes)

1. **Spike** (before committing): boot a minimal Alpine image in v86 from a snapshot on a mid-range laptop and a low-end laptop; measure download size, time to prompt and memory; prove the 9p + serial check loop. Go/no-go.
2. Drills, checkers and Pyodide (cheapest, mobile-friendly; covers C01, C04, C05, C06, C10, C16, C22, C27).
3. The Linux terminal for C02, C06 and C09 (largest learner benefit), then C01, C04, C05-L09.
4. Simulations SIM-NET and SIM-PIPE, then SIM-K8S, then the rest.
5. `linux-net` (two machines) last: it doubles memory use.

## 8. Risks

| Risk | Mitigation |
|---|---|
| Too slow or heavy on low-end devices | Spike first; snapshots; small image; fall back to the local lab |
| A dependency changes licence or stops being maintained | Pin versions; record licences in `10_Content_Quality_Reviews`; keep the local lab as the reference |
| Alpine differences confuse learners | State differences in each lesson; the local Ubuntu/Rocky lab is the source of truth |
| Static host file-size limits | Chunked images; confirm host limits before launch |
| Simulations oversimplify | Each scenario lists its simplifications and links to the real lab |
