# C11-LAB26 Security gates for orders-api and inventory-api

> Lesson: [C11-L26 Automated security checks in the pipeline](../../lessons/L26_Automated_Security_Checks_In_The_Pipeline.md) · Tier: `saas-free` · Cost: free on a public GitHub repository (code scanning is free for public repositories); scanners also run locally · About 180 minutes · Status: draft; the gating policy was run, the workflow and scanners were not

## Objective

Add a security stage to the `orders-api` (Node.js) and `inventory-api` (.NET) pipelines: Gitleaks, Semgrep Community Edition, dependency and image scanning with Trivy, and a CycloneDX SBOM attached to the build. Plant a fake secret, a vulnerable dependency and an injection flaw on a branch. Success: each planted issue fails the pull request at the right stage with a SARIF alert, an approved time-limited exception lets one medium finding pass, and `main` stays green.

## Environment and cost

A Linux shell with Python 3, Git, Docker (for the image scan) and a free GitHub account with a **public practice repository**. Install the scanners from their official release pages (pin the versions you choose); nothing here installs them for you. No paid services.

## Prerequisites

Sections 1 to 8 of C11-L26; the hardened workflow habits from C11-L25 (pinned actions, least privilege).

## What you start with

`bash setup.sh` creates `~/c11-lab26` with `planted/` (a small project with a command-injection flaw and an old `lodash` pin), `sample/trivy-sample.json` (a synthetic report in Trivy's JSON shape, IDs `SYNTH-xxxx`), `policy_gate.py`, `exceptions.json` and `workflows/security.yml` (a starting workflow with placeholder SHAs).

## Steps

1. `bash setup.sh`, `cd ~/c11-lab26`, `python3 policy_gate.py --selftest`. Read `policy_gate.py` (its header explains the policy).
2. Apply the policy to the sample: `python3 policy_gate.py sample/trivy-sample.json --exceptions exceptions.json --block CRITICAL,HIGH,MEDIUM --fixed-only; echo $?`. Which findings block, which are waived, which are informational, and why?
3. "Upgrade" the critical dependency by writing `trivy-fixed.json` (the sample without `SYNTH-0001`), add a second time-limited exception to `exceptions.json` for the other blocking finding (owner, reason, expiry within 30 days), and run the gate again until it exits 0. Run it once with `--today 2099-01-01` and explain the result.
4. Create your practice repository on GitHub from `planted/` (both services if you have them; the .NET service uses `dotnet list package --vulnerable` or Trivy) and copy `workflows/security.yml` to `.github/workflows/`. Replace every placeholder SHA with a real one and pin the scanner versions you install.
5. On three branches, plant one problem each: (a) a fake token such as `ghp_` plus 36 random letters and digits, (b) the vulnerable dependency, (c) the injection flaw. Open a pull request from each and record which job failed and the alert title in the Security tab. Add a `.trivyignore.yaml` entry with an expiry for one medium finding and show that pull request passing.
6. Add the SBOM step output (`sbom.cdx.json`) as a build artifact and open it: find the package list.
7. Run `bash check.sh` (policy, workflow structure, and the real scanners if installed).

## Validation

```bash
bash check.sh
```

It runs the policy self-test, confirms the original report is blocked, that your fixed report with time-limited exceptions passes, that expired exceptions block again, that the workflow mentions the six required pieces, and then runs Gitleaks and Semgrep on `planted/` if they are installed (SKIP otherwise). The GitHub-side evidence (alerts, green `main`, SBOM artifact) is checked by reviewing your pull requests.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Gate exits 0 on the original report | Policy does not block MEDIUM, or `--fixed-only` hides everything | Check `--block` and the fixed versions in the report |
| `ERROR exception ... is missing owner` | An exception lacks a required field | Add owner, reason and expires |
| SARIF upload rejected | Missing `security-events: write`, bad path, fork limits | Grant to that job only; check the path |
| Gitleaks finds nothing | Scanned a shallow clone | `fetch-depth: 0` |
| Trivy database download fails | No network or rate limit | Retry; cache the database; see the Trivy documentation for mirrors |

## Cleanup

```bash
bash cleanup.sh
```

Delete the practice repository on GitHub when finished, and never reuse a token you planted.

## Stretch goals

- Add `trivy config` for the Compose and Dockerfile files and decide what blocks.
- Add a nightly scheduled workflow that rescans the latest image and opens an issue on new HIGH findings.
- Compare Semgrep Community Edition and Opengrep results on `planted/`.
