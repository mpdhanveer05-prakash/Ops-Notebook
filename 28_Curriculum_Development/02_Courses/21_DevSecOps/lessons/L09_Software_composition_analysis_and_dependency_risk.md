---
id: C21-L09
title: "Software composition analysis and dependency risk"
course: C21
module: C21-M3
lesson_number: 9
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Most of a modern application's code is not written by the team that deploys it — it comes from npm packages, Python wheels, NuGet packages, and their transitive dependencies. Software composition analysis (SCA) scans the full dependency tree against vulnerability databases and flags insecure, outdated, or malicious packages. This lesson scans all Brewbase services, reconciles findings across tools, automates dependency updates with Renovate, and applies a lockfile control against install-script packages.

## 2. Prerequisites

- C21-L05: Static analysis with Semgrep CE and Opengrep

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain how SCA tools match lockfile entries to vulnerability databases
2. Scan Brewbase Node.js, .NET and Python dependencies with OSV-Scanner and Trivy
3. Configure automated dependency update PRs with Renovate grouping and safe auto-merge
4. Evaluate typosquatting and malicious-package risk and apply lockfile controls

## 4. Conceptual explanation

### How SCA works

SCA tools parse lockfiles (package-lock.json, requirements.txt, packages.lock.json, Gemfile.lock) to extract the exact version of every package, including transitive dependencies. They then match each package-version pair against vulnerability databases:

| Database | Coverage | URL |
|---|---|---|
| **CVE / NVD** | Broad; maintained by NIST | nvd.nist.gov |
| **GitHub Advisory Database (GHSA)** | npm, PyPI, Maven, NuGet, Go, Rust | github.com/advisories |
| **OSV (Open Source Vulnerabilities)** | Multi-ecosystem; aggregates GHSA + others | osv.dev |

**OSV is the most comprehensive open database** — it aggregates from GHSA, Python Advisory Database, Go vulnerability database, Rust advisory database, and others.

### Transitive dependencies dominate risk

For a typical Node.js service:
- Direct dependencies: 30–60 packages
- Total (including transitive): 500–1,500 packages

Most vulnerabilities are in transitive dependencies — packages your direct dependency depends on. Fixing a transitive vulnerability often requires updating a direct dependency to a version that uses a patched transitive dependency.

```
brewbase-orders-api
└── express@4.18.2
    └── body-parser@1.20.1
        └── qs@6.11.0  ← CVE-2022-24999 (prototype pollution)
```

### OSV-Scanner

OSV-Scanner from Google scans lockfiles against the OSV database:

```bash
osv-scanner scan --lockfile=package-lock.json
osv-scanner scan --lockfile=requirements.txt
osv-scanner scan -r .  # recursive: finds all lockfiles
```

### Trivy for SCA

Trivy's filesystem scanner (`trivy fs`) scans directories for vulnerable dependencies:

```bash
trivy fs --scanners vuln services/orders-api/
trivy fs --scanners vuln,license services/orders-api/  # + licence compliance
```

### Renovate for automated updates

Renovate creates pull requests to update dependencies. Configured via `renovate.json` or `renovate.json5`:

```json
{
  "extends": ["config:base"],
  "packageRules": [
    {
      "matchPackagePatterns": ["*"],
      "matchUpdateTypes": ["patch"],
      "automerge": true,
      "groupName": "all patch updates"
    },
    {
      "matchPackagePatterns": ["*"],
      "matchUpdateTypes": ["minor"],
      "groupName": "all minor updates",
      "automerge": false
    }
  ],
  "vulnerabilityAlerts": {
    "labels": ["security"],
    "enabled": true
  }
}
```

**Safe auto-merge rules:**
- Patch updates with passing tests: auto-merge
- Minor updates: PR for review; auto-merge after 2 days with no blockers
- Major updates: manual review required
- Security fixes: auto-merge for patch; PR for major version security fix

### Malicious packages and typosquatting

**Typosquatting:** Attackers publish packages with names similar to popular packages:
- `color` (legitimate) vs `colours` (malicious)
- `express` (legitimate) vs `expres` (malicious)
- `lodash` (legitimate) vs `1odash` (note: numeral 1 instead of letter l)

**Install scripts:** npm's `preinstall`, `install`, and `postinstall` hooks run arbitrary code during `npm install`. A malicious package can exfiltrate environment variables (including secrets) at install time, before any scanner runs.

**Controls:**
- `npm config set ignore-scripts true` — disable install scripts globally (may break some packages)
- Use lockfiles and verify integrity hashes (`npm ci`, not `npm install`)
- Block specific packages with `.npmrc`: `@compromised/package:registry=https://blocked.example.com`
- Use a private registry proxy (Nexus, Artifactory) with an approved package list

## 5. Architecture and working principles

```mermaid
graph TD
    LOCKFILE[package-lock.json\nrequirements.txt\n*.lock]
    OSV_SCANNER[OSV-Scanner\nosv.dev database]
    TRIVY[Trivy fs\n--scanners vuln]
    FINDINGS[Findings\nCVE IDs, severity, fix version]
    DEFECTDOJO[DefectDojo\naggregation and triage]
    RENOVATE[Renovate\nauto-update PRs]
    CI[CI pipeline\nfail on critical CVEs]

    LOCKFILE --> OSV_SCANNER
    LOCKFILE --> TRIVY
    OSV_SCANNER --> FINDINGS
    TRIVY --> FINDINGS
    FINDINGS --> DEFECTDOJO
    DEFECTDOJO --> CI
    RENOVATE --> LOCKFILE

    style FINDINGS fill:#ea4335,color:#fff
    style RENOVATE fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The npm supply chain attack that install scripts enabled:** In 2022, the `node-ipc` package (a transitive dependency used by Vue CLI) was modified by its maintainer to wipe files on systems with Russian/Belarusian IPs. The malicious code ran via a `postinstall` hook during `npm install`. Teams that had `ignore-scripts=true` or used `npm ci` with a lockfile from before the attack were protected. Teams that ran `npm install` without a lockfile pulled the malicious version. Post-incident: `npm ci` (not `npm install`) mandated in all CI pipelines; `ignore-scripts=true` evaluated per package.

**The 847-day old vulnerability that nobody noticed:** A security team audited their Brewbase equivalent and found a critical CVE (remote code execution) in a transitive dependency that had been present for 847 days. The fix was a minor version bump of the direct dependency. The team had no SCA in their pipeline and relied only on GitHub's Dependabot (which was not configured to send notifications). Post-incident: OSV-Scanner with `--fail-on-severity critical` added to CI; DefectDojo tracking all open CVEs with SLAs.

**The Renovate PR that broke production:** A team had Renovate configured to auto-merge all patch updates. A patch update to a database driver changed a default connection option, causing all connections to fail. Post-incident: auto-merge limited to packages with comprehensive test suites; integration tests added to the CI gate for auto-merge eligibility.

## 7. Technical demonstration

```bash
# Install tools
# OSV-Scanner
curl -L https://github.com/google/osv-scanner/releases/latest/download/osv-scanner_linux_amd64 \
  -o /usr/local/bin/osv-scanner && chmod +x /usr/local/bin/osv-scanner

# Trivy
brew install aquasecurity/trivy/trivy

# --- Scan all Brewbase services ---
echo "=== OSV-Scanner: orders-api ==="
osv-scanner scan -r services/orders-api/ \
  --format json \
  --output osv-orders.json

echo "=== Trivy: all services ==="
trivy fs \
  --scanners vuln,license \
  --format json \
  --output trivy-services.json \
  services/

# --- Reconcile findings ---
# Parse OSV output
cat osv-orders.json | jq '.results[].packages[].vulnerabilities[] | {
  package: .packages[0].package.name,
  cve: .aliases[0],
  severity: .database_specific.severity,
  fixed_version: .affected[0].ranges[0].events[] | select(.fixed) | .fixed
}'

# Trivy output
cat trivy-services.json | jq '.Results[].Vulnerabilities[] | {
  package: .PkgName,
  cve: .VulnerabilityID,
  severity: .Severity,
  fixed: .FixedVersion
}'

# --- Configure Renovate ---
cat > renovate.json << 'EOF'
{
  "$schema": "https://docs.renovatebot.com/renovate-schema.json",
  "extends": ["config:base"],
  "packageRules": [
    {
      "matchPackagePatterns": ["*"],
      "matchUpdateTypes": ["patch"],
      "automerge": true,
      "automergeType": "pr",
      "groupName": "all patch updates",
      "groupSlug": "patch"
    },
    {
      "matchPackagePatterns": ["*"],
      "matchUpdateTypes": ["minor"],
      "groupName": "all minor updates",
      "groupSlug": "minor",
      "schedule": ["on monday and thursday"],
      "automerge": false
    },
    {
      "matchDepTypes": ["devDependencies"],
      "automerge": true,
      "groupName": "dev dependency updates"
    }
  ],
  "vulnerabilityAlerts": {
    "labels": ["security", "vulnerabilities"],
    "enabled": true,
    "automerge": true
  }
}
EOF

# --- Block install-script packages ---
# .npmrc
cat >> services/orders-api/.npmrc << 'EOF'
# Disable install scripts by default for security
# Individual exceptions must be reviewed and added explicitly
ignore-scripts=true
EOF

# npm ci respects lockfile exactly; npm install may update versions
# Always use npm ci in CI pipelines
npm ci --prefix services/orders-api/
```

## 8. Hands-on lab

See [labs/LAB09_sca/README.md](../labs/LAB09_sca/README.md).

**Goal:** Scan all Brewbase services with OSV-Scanner and Trivy (and optionally Snyk free tier); reconcile the differences; fix the two highest-risk direct upgrades; configure Renovate grouping rules; block an install-script package with npm configuration.

**Success criteria:**
- Both tools run against all services; findings reconciled in a table
- Two highest-risk direct upgrades applied; services still passing tests
- Renovate config with auto-merge for patches and grouped minors
- One install-script package blocked in `.npmrc` with justification

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Scanning only direct dependencies | Transitive vulnerabilities missed | Use `osv-scanner -r` or `trivy fs`; both include transitive |
| Auto-merging minor updates without tests | Breaking changes deployed silently | Require CI tests to pass before auto-merge; monitor for failures |
| Fixing CVEs in transitive without a lockfile | Different version installed on each `npm install` | Use `npm ci`; pin lockfile in CI |
| `ignore-scripts=true` breaks build | Some packages require install scripts | Whitelist specific packages in `.npmrc`: `//registry.npmjs.org/@package/name:ignore-scripts=false` |

## 10. Best practices

1. **Use `npm ci` (not `npm install`) in CI pipelines** — `npm ci` installs exactly the lockfile version; `npm install` may update within the semver range.
2. **Fail CI on CRITICAL CVEs with a confirmed fix version** — a critical CVE with no fix version blocks all PRs unnecessarily; fail only when a fix is available.
3. **Auto-merge patch security fixes** — a vulnerability with a patch update available should be fixed automatically; manual review delays increase exposure time.
4. **Scan the dependency tree, not just the manifest** — `package.json` lists direct dependencies; the lockfile reveals the full transitive tree; scan the lockfile.
5. **Use a private registry proxy for supply-chain control** — Nexus or Artifactory can deny-list known-malicious packages before they reach developers.

## 11. Knowledge check

1. Transitive dependencies are:
   a) Dependencies you imported from a third-party registry that you documented in package.json
   b) Packages that your direct dependencies depend on, not explicitly listed in your manifest
   c) Dependencies used only in test code
   d) Packages shared between multiple microservices in a monorepo

2. OSV-Scanner differs from GitHub Dependabot in that:
   a) OSV-Scanner is a paid tool; Dependabot is free
   b) OSV-Scanner scans against the OSV database (multi-ecosystem, open) and can be run locally in CI; Dependabot is a hosted service tied to GitHub
   c) Dependabot scans only npm; OSV-Scanner covers all languages
   d) OSV-Scanner requires a container to run; Dependabot is a CLI tool

3. The primary risk of npm `postinstall` scripts in a dependency is:
   a) They increase the size of the installed package
   b) They run arbitrary code during `npm install`, potentially exfiltrating secrets or compromising the developer's machine
   c) They cause slower CI builds
   d) They are deprecated in npm v9 and later

4. Renovate auto-merge of patch updates is safer than auto-merge of minor updates because:
   a) Patch updates have no test coverage requirements
   b) Semantic versioning defines patch updates as backward-compatible bug fixes, reducing the risk of breaking changes
   c) Minor updates always introduce new CVEs
   d) Renovate validates patch updates against more vulnerability databases

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Build a reconciliation table from OSV-Scanner and Trivy findings for Brewbase orders-api. For each package with a vulnerability: list the package name, CVE ID, severity, affected version, fix version, and which tool(s) found it. Explain one finding that appears in one tool but not the other.
2. Research the OWASP Dependency-Check tool. For which language ecosystems is it most useful? How does its scanning approach (using the NVD rather than OSV) differ from OSV-Scanner? When would you use both tools together?
3. Write a Renovate configuration for Brewbase that (a) groups all Kubernetes-related packages into one PR, (b) auto-merges patch updates to devDependencies, (c) sends security vulnerability PRs immediately (no schedule), and (d) requires 2 days of stability before auto-merging minor updates.

## 13. Lesson summary

SCA scans the full transitive dependency tree against vulnerability databases (CVE, GHSA, OSV). Transitive dependencies — often 10–50× more packages than direct dependencies — are where most vulnerabilities live. OSV-Scanner and Trivy provide open-source, CI-ready scanning; run both and reconcile findings. Automate updates with Renovate: auto-merge patches, group minors, require review for majors. Install-script attacks run code at `npm install` time — disable with `ignore-scripts=true` and use `npm ci` in CI. Fail on CRITICAL CVEs with confirmed fix versions; track everything else in DefectDojo with SLAs.

## 14. Further learning

- [OSV-Scanner](https://google.github.io/osv-scanner/) — CLI and CI integration
- [Trivy filesystem scanning](https://aquasecurity.github.io/trivy/latest/docs/target/filesystem/) — vulnerability and license scanning
- [Renovate documentation](https://docs.renovatebot.com/) — configuration options and auto-merge
- [OSV.dev](https://osv.dev/) — open vulnerability database
- [CISA Known Exploited Vulnerabilities](https://www.cisa.gov/known-exploited-vulnerabilities-catalog) — actively exploited CVEs
