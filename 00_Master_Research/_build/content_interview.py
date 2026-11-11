"""Interview preparation guidance (topic areas -> what is tested -> resource keys)."""

INTERVIEW_AREAS = [
 ("Linux & troubleshooting", "Live debugging of a broken server (disk full, service down, permissions, DNS, high load); explaining boot, processes, signals, memory, file descriptors.",
  ["sadservers", "overthewire_bandit", "gregg_linuxperf", "devops_exercises"]),
 ("Networking", "'What happens when you type a URL', DNS resolution, TCP handshake, TLS, HTTP status codes, load balancers, subnetting a VPC, debugging connectivity.",
  ["cloudflare_learning", "mdn_http", "tls13_xargs", "practical_networking_subnetting", "messwithdns"]),
 ("Coding & scripting", "Bash/Python scripting tasks (parse logs, call an API, automate a fix); at FAANG/product companies also data-structures and algorithms rounds, often in Python or Go.",
  ["tech_interview_handbook", "exercism", "automate_boring", "gobyexample"]),
 ("CI/CD & release engineering", "Design a pipeline for a microservice; branching strategy; secrets; rollback; blue-green vs canary; how you would speed up a slow pipeline.",
  ["gha_docs", "fowler_ci", "argo_rollouts", "owasp_cicd_top10", "trunk_based"]),
 ("Containers & Kubernetes", "Dockerfile optimisation; Pod lifecycle; Services and ingress/Gateway API; debugging CrashLoopBackOff/Pending; RBAC; resource limits; upgrades. Often hands-on.",
  ["learnk8s_troubleshooting", "k8s_docs", "killercoda", "dockerfile_best_practices"]),
 ("Infrastructure as Code & cloud", "Terraform state, modules and drift; designing a secure multi-AZ VPC; IAM least privilege; cost trade-offs; managed vs self-hosted.",
  ["terraform_best_practices", "aws_well_architected", "azure_architecture_center", "tf_aws_modules"]),
 ("Observability & SRE", "Defining SLIs/SLOs for a service; alerting philosophy; how you investigated an incident; postmortems; capacity planning.",
  ["sre_book", "sre_workbook", "art_of_slos", "pagerduty_incident_response", "danluu_postmortems"]),
 ("System design / NALSD", "Design a URL shortener, log pipeline, CI system or monitoring system with concrete numbers (QPS, storage, bandwidth), failure modes and trade-offs.",
  ["system_design_primer", "sre_workbook", "aws_builders_library", "kleppmann_notes"]),
 ("Security", "Secrets management, supply-chain security, container hardening, OWASP Top 10, IAM design, incident response for a leaked credential.",
  ["owasp_top10", "owasp_cheatsheets", "vault_docs", "sigstore", "k8s_security_checklist"]),
 ("Behavioural", "STAR stories about incidents, conflict, ownership, mistakes and learning; Amazon-style leadership principles; collaboration with developers.",
  ["tech_interview_handbook", "how_complex_systems_fail"]),
]

PRACTICE_PLAN = [
 "Weeks 1-2: daily SadServers/KodeKloud Engineer task + one networking 'explain it' answer recorded aloud.",
 "Weeks 3-4: rebuild one portfolio project from scratch without notes; write the README as if for a reviewer.",
 "Weeks 5-6: two system-design problems per week (draw, estimate, discuss failure modes); one coding problem per day for product-company targets.",
 "Ongoing: prepare 6-8 STAR stories (an incident, an automation that saved time, a disagreement, a failure, a security issue, a cost saving).",
 "Before each interview: read the JD, map every listed tool to a story or project, and prepare questions about on-call, SLOs and deployment frequency.",
]
