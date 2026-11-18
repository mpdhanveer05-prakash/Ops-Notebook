# C11-L24 Practical assignment: reference solution and marking notes

## Fixes and guards

The reference files are in `labs/LAB24_*/files/solution/`. Summary:

| Fault | Cause | Fix | Guard |
|---|---|---|---|
| A stale configuration | Single-file bind mount of `active.conf`; `switch.sh` replaced it with `mv` and ignored `nginx -t` and reload failures | Directory mount; file in `conf.d` | `nginx -t` must pass, otherwise restore and exit 1; `verify_outside` after the switch |
| B pinned connections | Event streams kept old NGINX workers alive | `worker_shutdown_timeout 20s` | Clients reconnect; old workers bounded |
| C blind analysis | Wrong `job` label; empty result converted to 0; no minimum sample | Label `orders-api`; use `analyze.py` | No data fails; minimum sample; replay with a wrong label fails |
| D moved tag | `publish.sh` moved `stable`; rollback pulled `stable` | Immutable tags; no floating tag | Digest recorded in `state/releases.log`; rollback by digest |

## Fifth guard

```bash
live="$(curl -fs http://127.0.0.1:8080/version | sed -n 's/.*"instance": "\([^"]*\)".*/\1/p')"
[ "$live" = "$(cat state/active)" ] || { echo "RECORD MISMATCH: router serves $live, state says $(cat state/active)"; exit 1; }
```

Run it at the end of `release-bluegreen.sh`; test it by writing a wrong colour into `state/active`. (The stand-in reports its instance name, `blue` or `green`, in `/version`.)

## Incident note (shape of a good one, fault D)

- **Symptom:** rollback completed; `/version` reports `v3-bad`.
- **Evidence:** digest behind `stable` equals the digest of the v3-bad image; `state/releases.log` has the known-good digest for v1.
- **Cause:** the publish step moved the floating `stable` tag on every build; rollback deployed the tag.
- **Fix:** redeployed the recorded digest of v1.
- **Prevention:** publish refuses existing tags and moves no floating tag; rollback deploys digests only; replay test in the pipeline repository. Owner: release engineering; date given.

## Marking

| Criterion | Points |
|---|---|
| `check.sh` passes (four faults fixed and guarded) | 6 |
| Four incident notes with evidence, cause and a check-based prevention | 4 |
| Timeline with at least six timestamped events | 2 |
| Fifth guard demonstrated failing on a wrong record | 3 |

Pass: 12 of 15, with `check.sh` passing.
