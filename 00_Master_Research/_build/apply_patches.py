"""Apply verification-driven corrections (moved URLs, renames, deprecation notes) to the data files in place."""
import os

DATA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "data")
F = {"key": 0, "mod": 1, "also": 2, "name": 3, "url": 4, "pub": 5, "type": 6, "tech": 7, "rel": 8, "car": 9,
     "lvl": 10, "pre": 11, "nat": 12, "cost": 13, "reg": 14, "lab": 15, "cert": 16, "stg": 17, "out": 18,
     "why": 19, "top": 20, "note": 21}

PATCHES = {
    "linux_journey": {"url": "https://labex.io/linuxjourney", "pub": "LabEx (Linux Journey content, originally created by Cindy Quach)",
                      "note": "linuxjourney.com now redirects to LabEx; lessons remain free"},
    "tlcl": {"url": "https://linuxcommand.org/", "note": "The free PDF (Creative Commons licence) is linked from LinuxCommand.org; the former tlcl.php page now redirects to the home page; print edition paid"},
    "ubuntu_server_docs": {"url": "https://ubuntu.com/server/docs/"},
    "systemd_docs": {"note": "Man pages are published on freedesktop.org"},
    "practical_networking_subnetting": {"url": "https://www.practicalnetworking.net/stand-alone/subnetting-mastery/"},
    "artifactory_docs": {"url": "https://docs.jfrog.com/artifactory/docs/getting-started"},
    "owasp_cicd_top10": {"url": "https://owasp.org/projects/top-10-cicd-security-risks"},
    "gha_docs": {"note": "Free minutes for public repositories; private repos have monthly quotas. The Node 20 action runtime was removed in September 2026 - use action versions built for Node 24"},
    "jenkins_docs": {"note": "Prefer Pipeline-as-code (Jenkinsfile) over freestyle jobs; current Jenkins releases require Java 21 or 25"},
    "learnk8s_troubleshooting": {"url": "https://learnkube.com/troubleshooting-deployments", "pub": "LearnKube (formerly learnk8s)"},
    "gateway_api": {"note": "Official successor to Ingress. The community ingress-nginx controller was retired (no patches since March 2026) - see deprecations report"},
    "nana_k8s": {"note": "Recorded 2021; its Ingress examples use ingress-nginx, which is now retired - learn Gateway API alongside"},
    "helm_docs": {"note": "Helm 4 was released in November 2025 (Helm 3 security fixes end February 2027); Bitnami's 2025 image/chart catalogue changes break many older tutorials"},
    "k8s_patterns_ebook": {"url": "https://www.redhat.com/rhdc/managed-files/cl-oreilly-kubernetes-patterns-ebook-399085-202306-en.pdf",
                           "pub": "Bilgin Ibryam & Roland Huß (O'Reilly); complimentary copy hosted by Red Hat", "cost": "F", "reg": "N",
                           "note": "Official complimentary PDF of the 2nd edition (2023) hosted by Red Hat; also listed in the Red Hat Developer e-book library"},
    "gke_docs": {"url": "https://docs.cloud.google.com/kubernetes-engine/docs"},
    "gcp_docs": {"url": "https://docs.cloud.google.com/docs"},
    "gcp_architecture_center": {"url": "https://docs.cloud.google.com/architecture"},
    "cloud_run_docs": {"url": "https://docs.cloud.google.com/run/docs"},
    "gcp_deploy_strategies": {"url": "https://docs.cloud.google.com/architecture/application-deployment-and-testing-strategies"},
    "aws_workshops": {"name": "AWS Workshops (AWS Builder Center)", "url": "https://builder.aws.com/build/workshops",
                      "note": "Moved from workshops.aws to AWS Builder Center; workshop content free, running it in your own account costs money"},
    "aws_builders_library": {"url": "https://builder.aws.com/learn/topics/builders-library",
                             "note": "Moved from aws.amazon.com/builders-library to AWS Builder Center"},
    "aws_free_tier": {"note": "Payment method required. Accounts created on or after 15 July 2025 get a credit-based free plan (up to 6 months, up to USD 200 in credits) instead of the old 12-month free tier - see deprecations report"},
    "google_skills": {"name": "Google Skills (formerly Google Cloud Skills Boost)", "url": "https://www.skills.google/",
                      "note": "Rebranded from Google Cloud Skills Boost (announced October 2025); some content no-cost, many labs need credits or a subscription"},
    "ms_learn_az900": {"note": "The other AZ-900 paths continue from this page; the free Microsoft Learn sandboxes have been discontinued"},
    "ms_learn_az104": {"note": "Exam is paid; learning content free. Free Learn sandboxes were discontinued - use Azure for Students or a free account for exercises"},
    "bicep_learn": {"lab": "P", "note": "Free Learn sandboxes were discontinued - exercises need your own subscription (Azure for Students works). Bicep docs: https://learn.microsoft.com/en-us/azure/azure-resource-manager/bicep/"},
    "owasp_top10": {"url": "https://top10.owasp.org/", "note": "OWASP Top 10:2025 is the current edition (release candidate November 2025, final early 2026)"},
    "owasp_api_top10": {"url": "https://api-security.owasp.org/"},
    "juice_shop": {"url": "https://owasp.org/projects/juice-shop"},
    "dependency_check": {"url": "https://owasp.org/projects/dependency-check",
                         "note": "Source moved to https://github.com/dependency-check/DependencyCheck (the old jeremylong repository is archived); an NVD API key is recommended"},
    "owasp_devsecops_guideline": {"url": "https://owasp.org/projects/devsecops-guideline"},
    "semgrep_docs": {"url": "https://docs.semgrep.dev/"},
    "elastic_docs": {"note": "All Elastic on-demand training was made free in December 2025: https://www.elastic.co/training/free ; licences include AGPL/ELv2/SSPL options"},
    "loki_docs": {"note": "Promtail reached end of life on 2026-03-02 - use Grafana Alloy for log collection"},
    "jaeger_docs": {"note": "Jaeger v1 reached end of life on 2025-12-31; use Jaeger v2, built on the OpenTelemetry Collector"},
    "observability_eng_book": {"name": "Observability Engineering, 2nd Edition (free e-book offered by Honeycomb)",
                               "url": "https://www.honeycomb.io/observability-engineering-oreilly-book",
                               "note": "Second edition (2026) was largely rewritten; free download with registration; vendor-sponsored copy"},
    "pagerduty_incident_response": {"name": "PagerDuty Incident Response Guide", "url": "https://docs.pagerduty.com/ops-guides/incident-response-guide",
                                    "note": "Moved from response.pagerduty.com to PagerDuty Docs. Postmortem guide: https://postmortems.pagerduty.com/"},
    "red_method": {"url": "https://grafana.com/blog/the-red-method-how-to-instrument-your-services/"},
    "cncf_platforms_whitepaper": {"note": "Published on the TAG App Delivery site, which was archived after the May 2025 CNCF TAG restructure; content remains available at the same URL"},
    "cncf_maturity_model": {"note": "Published on the archived TAG App Delivery site (v1 completed October 2023); content remains available at the same URL"},
    "crossplane_docs": {"url": "https://docs.crossplane.io/latest/"},
    "salt_docs": {"url": "https://docs.saltproject.io/en/latest/"},
    "aws_cicd_whitepaper": {"name": "AWS Well-Architected DevOps Guidance", "url": "https://docs.aws.amazon.com/wellarchitected/latest/devops-guidance/devops-guidance.html",
                            "note": "The former 'Practicing CI/CD on AWS' whitepaper URL now redirects here"},
    "boto3_docs": {"url": "https://docs.aws.amazon.com/boto3/latest/"},
    "opensearch_docs": {"url": "https://docs.opensearch.org/latest/"},
    "cilium_docs": {"url": "https://docs.cilium.io/en/stable/"},
    "podman_docs": {"url": "https://docs.podman.io/en/latest/"},
    "argocd_docs": {"url": "https://argo-cd.readthedocs.io/en/stable/"},
    "argo_rollouts": {"url": "https://argo-rollouts.readthedocs.io/en/stable/"},
    "vmware_hol": {"url": "https://labs.hol.vmware.com/HOL", "note": "Free with registration; VMware stated in June 2025 that all labs are free"},
    "srecon": {"url": "https://www.usenix.org/conference/srecon"},
    "linkerd_docs": {"url": "https://linkerd.io/docs/overview/"},
    "lfs162": {"note": "Free (USD 0) with Linux Foundation account; 90 days of access"},
    "github_skills": {"name": "GitHub Learn (incl. GitHub Skills interactive courses)", "url": "https://learn.github.com/skills",
                      "note": "skills.github.com now redirects to GitHub Learn; free GitHub account required"},
    "finops_intro": {"url": "https://learn.finops.org/introduction-to-finops", "note": "Free course; paid certifications are offered on the same platform"},
    "salt_docs": {"url": "https://docs.saltproject.io/salt/user-guide/en/latest/index.html", "name": "Salt Project documentation (Salt User Guide)",
                  "note": "Full reference docs: https://docs.saltproject.io/en/latest/contents.html"},
    "runbook_template": {"note": "Template unchanged since 2019 but still applicable; adapt sections to your service"},
}


def main():
    seen = set()
    for fn in sorted(os.listdir(DATA)):
        if not fn.startswith("res_"):
            continue
        path = os.path.join(DATA, fn)
        with open(path, encoding="utf-8") as fh:
            lines = fh.read().split("\n")
        changed = False
        for i, line in enumerate(lines):
            if not line.strip() or line.lstrip().startswith("#"):
                continue
            parts = line.split("|")
            if len(parts) == 21:
                parts.append("")
            key = parts[0].strip()
            if key in PATCHES:
                for field, val in PATCHES[key].items():
                    assert "|" not in val, (key, field)
                    parts[F[field]] = val
                lines[i] = "|".join(parts)
                seen.add(key)
                changed = True
        if changed:
            with open(path, "w", encoding="utf-8") as fh:
                fh.write("\n".join(lines))
    missing = set(PATCHES) - seen
    print(f"patched {len(seen)} records; missing keys: {sorted(missing) or 'none'}")


if __name__ == "__main__":
    main()
