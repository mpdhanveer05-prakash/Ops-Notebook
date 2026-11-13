# C10-L07 Infrastructure automation and everything as code: reference solution

Status: the scoring arithmetic was computed by hand and checked with Python; the two scripts and the idempotence outputs below were run in Git Bash on Windows (GNU bash, Python 3.13.17) on 2026-11-13. Not run on Ubuntu 24.04. Scores are judgements; other defensible scores are accepted if justified and consistently multiplied.

## Task 1: scores and ranking

| # | Step | Freq | Pain | Risk | Score | Reason in one line |
|---|---|---|---|---|---|---|
| 3 | Copy archive to production | 16 | 2 | 4 | 128 | Frequent; a wrong version reaches customers |
| 8 | Check disk space | 20 | 2 | 3 | 120 | Frequent; a full disk was missed once |
| 4 | Edit NGINX by hand | 6 | 3 | 5 | 90 | A typo already caused an outage |
| 2 | Install packages from wiki | 3 | 4 | 4 | 48 | Missed packages three times; builds snowflakes |
| 5 | Restart in order | 16 | 1 | 3 | 48 | Quick but order mistakes cause errors |
| 1 | Create a VM | 3 | 4 | 3 | 36 | 45 minutes, wrong size twice |
| 6 | Add SSH key | 4 | 2 | 4 | 32 | Old keys never removed is a security gap |
| 9 | Restore database to test backup | 0.25 | 4 | 5 | 5 | Rare, long, never rehearsed |
| 7 | Rotate database password | 0.33 | 3 | 5 | 4.95 | Rare; once caused an outage |

(Arithmetic: 16×2×4 = 128; 20×2×3 = 120; 6×3×5 = 90; 3×4×4 = 48; 16×1×3 = 48; 3×4×3 = 36; 4×2×4 = 32; 0.25×4×5 = 5; 0.33×3×5 = 4.95.)

## Task 2: the three to automate first

- **Step 3** (128): replace the manual copy with the pipeline promoting the same artifact (L06), which also removes the wrong-version risk.
- **Step 4** (90): generate the server block from a template with an idempotent script, which removes the typo risk (non-score factor: it already caused an outage).
- **Step 8** (120): replace the manual check with a disk alert and a script that reports all five servers (the cheapest of the three).

An answer that picks 3, 8 and 2 instead is acceptable if the non-score factor is stated (step 2 builds snowflakes).

## Task 3: redesign and rehearse

- **Redesign or remove:** step 2 and step 1: bake the packages into a machine or container image and create test environments from code, so "install from a wiki page" disappears (rung 1 to rung 3).
- **Rehearse:** step 9 (restore). Its score is 5, but a backup that has never been restored is not yet a backup; schedule a quarterly restore drill and automate it once it is understood. Step 7 is a second acceptable choice.

## Task 4: idempotent scripts (run in a scratch folder)

`step4_nginx_host.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail
HOST="${1:?usage: step4_nginx_host.sh hostname}"
mkdir -p conf.d
target="conf.d/$HOST.conf"
desired="server {
    listen 80;
    server_name $HOST;
    location / { proxy_pass http://127.0.0.1:8080; }
}"
if [ -f "$target" ] && [ "$(cat "$target")" = "$desired" ]; then
  echo "unchanged"
else
  printf '%s\n' "$desired" > "$target"
  echo "changed"
fi
```

`step6_ssh_key.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail
KEY="${1:?usage: step6_ssh_key.sh 'ssh-ed25519 AAAA... comment'}"
mkdir -p ssh
touch ssh/authorized_keys
if grep -qxF "$KEY" ssh/authorized_keys; then
  echo "unchanged"
else
  printf '%s\n' "$KEY" >> ssh/authorized_keys
  echo "changed"
fi
```

Output when each is run twice with fake values (`store-12.example.test`, and the fake key `ssh-ed25519 AAAAFAKEKEYDATA asha@example.test`):

```text
changed
unchanged
```

Afterwards the NGINX file holds one `server` block and `authorized_keys` has one line. Marking: the second run must change nothing, and the key script must handle a key already present.

## Task 5: ladder

| Step | Now | Target |
|---|---|---|
| 3 Copy archive | rung 1 (manual copy) | rung 3 (pipeline deploys the promoted artifact from a declarative definition) |
| 4 NGINX hostname | rung 1 | rung 2 now (idempotent script), rung 3 later (templated or declarative config in Git) |
| 8 Disk check | rung 1 | rung 2 (script) then an alert, which is monitoring rather than a rung on this ladder |

## Marking notes

- 4 marks: all nine steps scored with reasons; arithmetic and ranking correct.
- 3 marks: three steps chosen with score-based and non-score reasons.
- 2 marks: one redesign/remove and one rehearse choice, each justified.
- 4 marks: both scripts idempotent as shown; `set -euo pipefail`; evidence of two runs.
- 2 marks: ladder placement sensible.
- 1 mark: no secrets or real names (fake key, example.test hostnames).
- Pass: 12 of 16. Common wrong answers: automating the easiest step regardless of score; scripts that append on every run; real or realistic-looking keys committed; confusing the ladder rungs with tools.
