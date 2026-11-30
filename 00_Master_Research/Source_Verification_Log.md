# Source Verification Log

> Every URL opened and checked; evidence recorded per resource · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Method

1. **Automated HTTP check** (`verify_urls.py`, Python standard library): GET each URL with redirects followed; record HTTP status, final URL, `<title>`/`og:title`, meta description and soft-404 patterns.
2. **GitHub repositories:** GitHub REST API - existence, `archived` flag, last push date, stars.
3. **YouTube videos/playlists:** oEmbed endpoint, which only returns a title for public, available videos.
4. **Relevance review:** every captured title was reviewed against the claimed resource; redirects to generic pages were treated as failures (e.g., the removed Google Cloud deployment-strategies article).
5. **Fallback for sites that block bots or fail TLS-chain validation on the research machine:** PowerShell (Windows TLS stack) re-check, then search-index corroboration of the exact URL and current content. Certificate validation was never disabled.
6. **Platform status and deprecations** were checked against official announcements (see Deprecated_And_Changed_Technologies.md).

## Results

- Candidate resources evaluated: **329** (core candidates + ranked reserves)
- Unique URLs checked (resource + note links): **424**
- Results by outcome (resource URLs): OK: 321, ERROR: 2, BLOCKED: 6
- Core catalogue: **250** verified resources; additional verified reserves: **67**; unverified/excluded: **12**
- Verification methods used for the core: HTTP GET: 220, YouTube oEmbed: 5, Search-index corroboration (site returns HTTP 403 to automated clients): 1, GitHub API: 22, Search-index corroboration (automated TLS chain validation failed): 1, HTTP GET (YouTube channel): 1

## Replacements made

- `bash_manual` -> `arch_wiki` (ArchWiki)
- `cloudflare_learning` -> `packet_tracer` (Getting Started with Cisco Packet Tracer)
- `gcp_deploy_strategies` -> `fowler_bluegreen` (BlueGreenDeployment and CanaryRelease (Martin Fowler bliki))
- `lfs169` -> `devops_directive_terraform` (DevOps Directive Terraform Course)
- `datadog_learning` -> `awesome_prom_alerts` (Awesome Prometheus Alerts)
- `flipkart_tech` -> `uber_blog` (Uber Engineering Blog)
- `(fill to target)` -> `gke_docs` (Google Kubernetes Engine (GKE) documentation)

## Unverified / excluded

| Key | Resource | Status | Reason |
|---|---|---|---|
| bash_manual | [GNU Bash Reference Manual](https://www.gnu.org/software/bash/manual/) | Unverified | URLError: <urlopen error [Errno 101] Network is unreachable> |
| cloudflare_learning | [Cloudflare Learning Center](https://www.cloudflare.com/learning/) | Unverified | Forbidden |
| gcp_deploy_strategies | [Application deployment and testing strategies (Google Cloud)](https://docs.cloud.google.com/architecture/application-deployment-and-testing-strategies) | Deprecated (Removed) | Google Cloud article URL now redirects to a generic 'Application development resources' index (checked 2026-11-11); replaced by Martin Fowler's blue-green/canary articles |
| play_with_docker | [Play with Docker](https://labs.play-with-docker.com/) | Deprecated (Shut down) | Site notice: Play with Docker unavailable from 2026-03-01 (deprecations report); use Docker docs, Killercoda or iximiuz Labs |
| play_with_k8s | [Play with Kubernetes](https://labs.play-with-k8s.com/) | Deprecated (Shut down) | Site notice: Play with Kubernetes unavailable from 2026-03-01 (deprecations report); use Killercoda, iximiuz Labs or kind |
| borg_omega_k8s | [Borg, Omega, and Kubernetes (ACM Queue)](https://queue.acm.org/detail.cfm?id=2898444) | Unverified | Forbidden |
| lfs169 | [Introduction to GitOps (LFS169)](https://training.linuxfoundation.org/training/introduction-to-gitops-lfs169/) | Deprecated (Inactive) | Linux Foundation course page redirects to 'Course Inactive' (checked 2026-11-11); use OpenGitOps, Argo CD and Flux docs instead |
| iso_27001 | [ISO/IEC 27001 Information security management systems](https://www.iso.org/standard/27001) | Unverified | Forbidden |
| datadog_learning | [Datadog Learning Center](https://learn.datadoghq.com/) | Unverified | Forbidden |
| learning_from_incidents | [Learning From Incidents in Software](https://www.learningfromincidents.io/) | Unverified | URLError: <urlopen error [SSL: SSLV3_ALERT_HANDSHAKE_FAILURE] ssl/tls alert handshake failure (_ssl.c:1035)> |
| space_paper | [The SPACE of Developer Productivity (ACM Queue)](https://queue.acm.org/detail.cfm?id=3454124) | Unverified | Forbidden |
| flipkart_tech | [Flipkart Tech Blog](https://blog.flipkart.tech/) | Unverified | Forbidden |

## Per-resource evidence (core catalogue)

| ID | Resource | Result | HTTP | Method | Evidence (page title / repo data) | Final URL (if redirected) | Checked |
|---|---|---|---|---|---|---|---|
| M01-001 | [CS50x: Introduction to Computer Science](https://cs50.harvard.edu/x/) | OK | 200 | HTTP GET | CS50x 2026 |  | 2026-11-30 |
| M01-002 | [Crash Course Computer Science (PBS Digital Studios)](https://www.youtube.com/playlist?list=PL8dPuuaLjXtNlUrzyH5r6jN9ulIgZBpdo) | OK | 200 | YouTube oEmbed | Computer Science |  | 2026-11-30 |
| M01-003 | [Operating Systems: Three Easy Pieces (OSTEP)](https://pages.cs.wisc.edu/~remzi/OSTEP/) | OK | 200 | HTTP GET | Operating Systems: Three Easy Pieces |  | 2026-11-30 |
| M01-004 | [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) | OK | 200 | HTTP GET | The Missing Semester of Your CS Education |  | 2026-11-30 |
| M01-005 | [Red Hat Topics (DevOps, virtualization, containers, storage and more)](https://www.redhat.com/en/topics) | OK | 200 | HTTP GET | Red Hat IT topics |  | 2026-11-30 |
| M01-006 | [Atlassian DevOps Guide](https://www.atlassian.com/devops) | OK | 200 | HTTP GET | What is DevOps? / Atlassian |  | 2026-11-30 |
| M01-007 | [The Twelve-Factor App](https://12factor.net/) | OK | 200 | HTTP GET | The Twelve-Factor App |  | 2026-11-30 |
| M01-008 | [Cloud Native Glossary](https://glossary.cncf.io/) | OK | 200 | HTTP GET | Cloud Native Glossary |  | 2026-11-30 |
| M01-009 | [Professor Messer CompTIA A+ Training Course (Core 1)](https://www.professormesser.com/free-a-plus-training/220-1201/220-1201-video/220-1201-training-course/) | OK | 200 | HTTP GET | Free CompTIA A+ 220-1201 Training Course - Professor Messer IT Certification Training Courses |  | 2026-11-30 |
| M02-001 | [Linux Journey](https://labex.io/linuxjourney) | OK | 200 | HTTP GET | Linux Journey Official Site / Learn Linux for Free |  | 2026-11-30 |
| M02-002 | [Linux Upskill Challenge](https://linuxupskillchallenge.org/) | OK | 200 | HTTP GET | Linux Upskill Challenge - Linux Upskill Challenge |  | 2026-11-30 |
| M02-003 | [Introduction to Linux (LFS101)](https://training.linuxfoundation.org/training/introduction-to-linux/) | OK | 200 | HTTP GET | Introduction to Linux (LFS101) - Linux Foundation - Education |  | 2026-11-30 |
| M02-004 | [OverTheWire: Bandit](https://overthewire.org/wargames/bandit/) | OK | 200 | HTTP GET | OverTheWire: Bandit |  | 2026-11-30 |
| M02-005 | [The Linux Command Line (William Shotts)](https://linuxcommand.org/) | OK | 200 | HTTP GET | LinuxCommand.org: Learn The Linux Command Line. Write Shell Scripts. |  | 2026-11-30 |
| M02-006 | [Greg's Wiki BashGuide (with Bash FAQ & Pitfalls)](https://mywiki.wooledge.org/BashGuide) | OK | 200 | HTTP GET | BashGuide - Greg's Wiki |  | 2026-11-30 |
| M02-007 | [ShellCheck (shell script linter)](https://www.shellcheck.net/) | OK | 200 | HTTP GET | ShellCheck – shell script analysis tool |  | 2026-11-30 |
| M02-008 | [ArchWiki](https://wiki.archlinux.org/) | OK | 200 | HTTP GET | ArchWiki | https://wiki.archlinux.org/title/Main_page | 2026-11-30 |
| M02-009 | [systemd documentation (systemd.io and man pages)](https://systemd.io/) | OK | 200 | HTTP GET | System and Service Manager |  | 2026-11-30 |
| M02-010 | [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) | OK |  | Search-index corroboration (site returns HTTP 403 to automated clients) | Red Hat Enterprise Linux documentation |  | 2026-11-11 |
| M02-011 | [Ubuntu Server documentation](https://ubuntu.com/server/docs/) | OK | 200 | HTTP GET | Ubuntu Server documentation |  | 2026-11-30 |
| M02-012 | [Brendan Gregg: Linux Performance](https://www.brendangregg.com/linuxperf.html) | OK | 200 | HTTP GET | Linux Performance |  | 2026-11-30 |
| M02-013 | [SadServers: Linux troubleshooting scenarios](https://sadservers.com/) | OK | 200 | HTTP GET | SadServers: Linux, DevOps & SRE Labs / Interview & Hiring Assessment |  | 2026-11-30 |
| M02-014 | [Windows Server documentation](https://learn.microsoft.com/en-us/windows-server/) | OK | 200 | HTTP GET | Windows Server documentation / Microsoft Learn |  | 2026-11-30 |
| M02-015 | [PowerShell documentation](https://learn.microsoft.com/en-us/powershell/) | OK | 200 | HTTP GET | PowerShell Documentation - PowerShell / Microsoft Learn |  | 2026-11-30 |
| M02-016 | [Under The Wire (PowerShell wargames)](https://underthewire.tech/) | OK | 200 | HTTP GET | underthewire-react |  | 2026-11-30 |
| M03-001 | [Computer Networks: A Systems Approach](https://book.systemsapproach.org/) | OK | 200 | HTTP GET | Computer Networks: A Systems Approach (6th Edition) — Computer Networks: A Systems Approach Version 6.2-dev do |  | 2026-11-30 |
| M03-002 | [Cisco Networking Academy: Networking Basics](https://www.netacad.com/courses/networking-basics) | OK | 200 | HTTP GET | Free Computer Networking Course by Cisco: Start Learning Now |  | 2026-11-30 |
| M03-003 | [Getting Started with Cisco Packet Tracer](https://www.netacad.com/courses/getting-started-cisco-packet-tracer) | OK | 200 | HTTP GET | Cisco Packet Tracer: A Free and Fun Course for Beginners |  | 2026-11-30 |
| M03-004 | [Professor Messer CompTIA Network+ (N10-009) Training Course](https://www.professormesser.com/network-plus/n10-009/n10-009-video/n10-009-training-course/) | OK | 200 | HTTP GET | Free Network+ Training - CompTIA N10-009 Training Course - Professor Messer IT Certification Training Courses |  | 2026-11-30 |
| M03-005 | [Practical Networking: Subnetting Mastery](https://www.practicalnetworking.net/stand-alone/subnetting-mastery/) | OK | 200 | HTTP GET | Subnetting Mastery – Learn to Subnet like a Pro! – Practical Networking .net |  | 2026-11-30 |
| M03-006 | [MDN Web Docs: HTTP](https://developer.mozilla.org/en-US/docs/Web/HTTP) | OK | 200 | HTTP GET | HTTP: Hypertext Transfer Protocol / MDN |  | 2026-11-30 |
| M03-007 | [The Illustrated TLS 1.3 Connection](https://tls13.xargs.org/) | OK | 200 | HTTP GET | The Illustrated TLS 1.3 Connection: Every Byte Explained |  | 2026-11-30 |
| M03-008 | [Mess With DNS](https://messwithdns.net/) | OK | 200 | HTTP GET | mess with dns |  | 2026-11-30 |
| M03-009 | [Wireshark User's Guide](https://www.wireshark.org/docs/wsug_html_chunked/) | OK | 200 | HTTP GET | Wireshark User’s Guide |  | 2026-11-30 |
| M03-010 | [NGINX documentation](https://nginx.org/en/docs/) | OK | 200 | HTTP GET | nginx documentation |  | 2026-11-30 |
| M03-011 | [nftables wiki (Linux firewalling)](https://wiki.nftables.org/) | OK | 200 | HTTP GET | nftables wiki | https://wiki.nftables.org/wiki-nftables/index.php/Main_Page | 2026-11-30 |
| M03-012 | [SSH Essentials: Working with SSH Servers, Clients, and Keys](https://www.digitalocean.com/community/tutorials/ssh-essentials-working-with-ssh-servers-clients-and-keys) | OK | 200 | HTTP GET | SSH Essentials: Working with SSH Servers, Clients, and Keys / DigitalOcean |  | 2026-11-30 |
| M03-013 | [Tech Fundamentals (Adrian Cantrill)](https://learn.cantrill.io/p/tech-fundamentals) | OK | 200 | HTTP GET | Tech Fundamentals / learn.cantrill.io |  | 2026-11-30 |
| M04-001 | [The Python Tutorial (official)](https://docs.python.org/3/tutorial/) | OK | 200 | HTTP GET | The Python Tutorial — Python 3.15.2 documentation |  | 2026-11-30 |
| M04-002 | [Automate the Boring Stuff with Python](https://automatetheboringstuff.com/) | OK | 200 | HTTP GET | Automate the Boring Stuff with Python - Automate the Boring Stuff with Python |  | 2026-11-30 |
| M04-003 | [Python for Everybody (PY4E)](https://www.py4e.com/) | OK | 200 | HTTP GET | PY4E - Python for Everybody |  | 2026-11-30 |
| M04-004 | [Exercism (Python, Go, Bash and 70+ language tracks)](https://exercism.org/) | OK | 200 | HTTP GET | Exercism |  | 2026-11-30 |
| M04-005 | [A Tour of Go](https://go.dev/tour/) | OK | 200 | HTTP GET | A Tour of Go |  | 2026-11-30 |
| M04-006 | [Go by Example](https://gobyexample.com/) | OK | 200 | HTTP GET | Go by Example |  | 2026-11-30 |
| M04-007 | [MDN JavaScript Guide](https://developer.mozilla.org/en-US/docs/Web/JavaScript/Guide) | OK | 200 | HTTP GET | JavaScript Guide - JavaScript / MDN |  | 2026-11-30 |
| M04-008 | [Learn X in Y Minutes (YAML, JSON, Bash, Python, Go, HCL and more)](https://learnxinyminutes.com/) | OK | 200 | HTTP GET | Learn X in Y Minutes: Scenic Programming Language Tours |  | 2026-11-30 |
| M04-009 | [jq Manual](https://jqlang.org/manual/) | OK | 200 | HTTP GET | jq 1.8 Manual |  | 2026-11-30 |
| M04-010 | [regex101](https://regex101.com/) | OK | 200 | HTTP GET | regex101: Online Regex Tester, Builder, Converter & Debugger |  | 2026-11-30 |
| M04-011 | [Postman Learning Center](https://learning.postman.com/) | OK | 200 | HTTP GET | Postman Docs / Postman Docs |  | 2026-11-30 |
| M05-001 | [Pro Git (book)](https://git-scm.com/book/en/v2) | OK | 200 | HTTP GET | Git |  | 2026-11-30 |
| M05-002 | [Learn Git Branching](https://learngitbranching.js.org/) | OK | 200 | HTTP GET | Learn Git Branching |  | 2026-11-30 |
| M05-003 | [Atlassian Git Tutorials](https://www.atlassian.com/git/tutorials) | OK | 200 | HTTP GET | Git Tutorials and Training / Atlassian Git Tutorial |  | 2026-11-30 |
| M05-004 | [GitHub Docs](https://docs.github.com/en) | OK | 200 | HTTP GET | GitHub Docs |  | 2026-11-30 |
| M05-005 | [GitHub Learn (incl. GitHub Skills interactive courses)](https://learn.github.com/skills) | OK | 200 | HTTP GET | GitHub Learn |  | 2026-11-30 |
| M05-006 | [GitLab Docs](https://docs.gitlab.com/) | OK | 200 | HTTP GET | GitLab Docs |  | 2026-11-30 |
| M05-007 | [Trunk Based Development](https://trunkbaseddevelopment.com/) | OK | 200 | HTTP GET | Introduction |  | 2026-11-30 |
| M05-008 | [Bitbucket Cloud documentation](https://support.atlassian.com/bitbucket-cloud/) | OK | 200 | HTTP GET | Bitbucket Cloud support / Bitbucket Cloud / Atlassian Support |  | 2026-11-30 |
| M06-001 | [GitHub Actions documentation](https://docs.github.com/en/actions) | OK | 200 | HTTP GET | GitHub Actions documentation - GitHub Docs |  | 2026-11-30 |
| M06-002 | [GitLab CI/CD documentation](https://docs.gitlab.com/ci/) | OK | 200 | HTTP GET | Get started with GitLab CI/CD / GitLab Docs |  | 2026-11-30 |
| M06-003 | [Jenkins User Documentation (Pipeline)](https://www.jenkins.io/doc/) | OK | 200 | HTTP GET | Jenkins User Documentation |  | 2026-11-30 |
| M06-004 | [Azure Pipelines documentation](https://learn.microsoft.com/en-us/azure/devops/pipelines/) | OK | 200 | HTTP GET | Azure Pipelines documentation - Azure DevOps / Microsoft Learn | https://learn.microsoft.com/en-us/azure/devops/pipelines/?view=azure-devops | 2026-11-30 |
| M06-005 | [Continuous Integration (Martin Fowler)](https://martinfowler.com/articles/continuousIntegration.html) | OK | 200 | HTTP GET | Continuous Integration |  | 2026-11-30 |
| M06-006 | [BlueGreenDeployment and CanaryRelease (Martin Fowler bliki)](https://martinfowler.com/bliki/BlueGreenDeployment.html) | OK | 200 | HTTP GET | Blue Green Deployment |  | 2026-11-30 |
| M06-007 | [Argo Rollouts documentation](https://argo-rollouts.readthedocs.io/en/stable/) | OK | 200 | HTTP GET | Argo Rollouts - Kubernetes Progressive Delivery Controller |  | 2026-11-30 |
| M06-008 | [Sonatype Nexus Repository documentation](https://help.sonatype.com/en/sonatype-nexus-repository.html) | OK | 200 | HTTP GET | Sonatype Nexus Repository |  | 2026-11-30 |
| M06-009 | [JFrog Artifactory documentation](https://docs.jfrog.com/artifactory/docs/getting-started) | OK | 200 | HTTP GET | Get Started with Binary Management (DevOps) |  | 2026-11-30 |
| M06-010 | [OWASP Top 10 CI/CD Security Risks](https://owasp.org/projects/top-10-cicd-security-risks) | OK | 200 | HTTP GET | OWASP Top 10 CI/CD Security Risks / OWASP Foundation |  | 2026-11-30 |
| M06-011 | [GitHub Actions: Secure use reference (security hardening)](https://docs.github.com/en/actions/reference/security/secure-use) | OK | 200 | HTTP GET | Secure use reference - GitHub Docs |  | 2026-11-30 |
| M06-012 | [Jenkins Zero to Hero (Abhishek Veeramalla)](https://github.com/iam-veeramalla/Jenkins-Zero-To-Hero) | OK | 200 | GitHub API | iam-veeramalla/Jenkins-Zero-To-Hero (last commit 2025-03-12, 10159 stars) |  | 2026-11-30 |
| M07-001 | [Docker documentation](https://docs.docker.com/) | OK | 200 | HTTP GET | Docker Docs |  | 2026-11-30 |
| M07-002 | [Docker: Get started guides and workshop](https://docs.docker.com/get-started/) | OK | 200 | HTTP GET | Docker Learn | https://docs.docker.com/learn/ | 2026-11-30 |
| M07-003 | [Docker Compose documentation](https://docs.docker.com/compose/) | OK | 200 | HTTP GET | Docker Compose / Docker Docs |  | 2026-11-30 |
| M07-004 | [Docker: Building best practices](https://docs.docker.com/build/building/best-practices/) | OK | 200 | HTTP GET | Building best practices / Docker Docs |  | 2026-11-30 |
| M07-005 | [Podman documentation](https://docs.podman.io/en/latest/) | OK | 200 | HTTP GET | What is Podman? — Podman documentation |  | 2026-11-30 |
| M07-006 | [OWASP Docker Security Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Docker_Security_Cheat_Sheet.html) | OK | 200 | HTTP GET | Docker Security - OWASP Cheat Sheet Series |  | 2026-11-30 |
| M07-007 | [iximiuz Labs](https://labs.iximiuz.com/) | OK | 200 | HTTP GET | iximiuz Labs - A hands-on learning platform for Linux, Docker, Kubernetes, and Networking |  | 2026-11-30 |
| M07-008 | [Containers From Scratch (Liz Rice, GOTO 2018)](https://www.youtube.com/watch?v=8fi7uSYlOdc) | OK | 200 | YouTube oEmbed | Containers From Scratch • Liz Rice • GOTO 2018 |  | 2026-11-30 |
| M07-009 | [Example Voting App (Docker samples)](https://github.com/dockersamples/example-voting-app) | OK | 200 | GitHub API | dockersamples/example-voting-app (last commit 2024-10-10, 5862 stars) |  | 2026-11-30 |
| M07-010 | [Docker Tutorial for Beginners: Full Course (TechWorld with Nana)](https://www.youtube.com/watch?v=3c-iBn73dDE) | OK | 200 | YouTube oEmbed | Docker Tutorial for Beginners [FULL COURSE in 3 Hours] |  | 2026-11-30 |
| M07-011 | [DevOps Directive Docker Course](https://github.com/sidpalas/devops-directive-docker-course) | OK | 200 | GitHub API | sidpalas/devops-directive-docker-course (last commit 2026-11-16, 3398 stars) |  | 2026-11-30 |
| M08-001 | [Kubernetes documentation](https://kubernetes.io/docs/home/) | OK | 200 | HTTP GET | Kubernetes Documentation / Kubernetes |  | 2026-11-30 |
| M08-002 | [Kubernetes Basics tutorial (kubernetes.io)](https://kubernetes.io/docs/tutorials/kubernetes-basics/) | OK | 200 | HTTP GET | Learn Kubernetes Basics / Kubernetes |  | 2026-11-30 |
| M08-003 | [Introduction to Kubernetes (LFS158)](https://training.linuxfoundation.org/training/introduction-to-kubernetes/) | OK | 200 | HTTP GET | Introduction to Kubernetes (LFS158) - Linux Foundation - Training |  | 2026-11-30 |
| M08-004 | [Killercoda interactive scenarios](https://killercoda.com/) | OK | 200 | HTTP GET | Killercoda Interactive Environments |  | 2026-11-30 |
| M08-005 | [Kubernetes The Hard Way](https://github.com/kelseyhightower/kubernetes-the-hard-way) | OK | 200 | GitHub API | kelseyhightower/kubernetes-the-hard-way (last commit 2025-04-10, 50903 stars) |  | 2026-11-30 |
| M08-006 | [A visual guide on troubleshooting Kubernetes deployments](https://learnkube.com/troubleshooting-deployments) | OK | 200 | HTTP GET | A visual guide on troubleshooting Kubernetes deployments |  | 2026-11-30 |
| M08-007 | [Kubernetes Failure Stories](https://k8s.af/) | OK | 200 | HTTP GET | Kubernetes Failure Stories |  | 2026-11-30 |
| M08-008 | [Kubernetes Patterns, 2nd Edition (free e-book)](https://www.redhat.com/rhdc/managed-files/cl-oreilly-kubernetes-patterns-ebook-399085-202306-en.pdf) | OK | 200 | HTTP GET | (PDF document) |  | 2026-11-30 |
| M08-009 | [kind (Kubernetes IN Docker)](https://kind.sigs.k8s.io/) | OK | 200 | HTTP GET | kind |  | 2026-11-30 |
| M08-010 | [Helm documentation](https://helm.sh/docs/) | OK | 200 | HTTP GET | Docs Home / Helm |  | 2026-11-30 |
| M08-011 | [Kustomize: declarative management of Kubernetes objects](https://kubernetes.io/docs/tasks/manage-kubernetes-objects/kustomization/) | OK | 200 | HTTP GET | Declarative Management of Kubernetes Objects Using Kustomize / Kubernetes |  | 2026-11-30 |
| M08-012 | [Kubernetes Gateway API](https://gateway-api.sigs.k8s.io/) | OK | 200 | HTTP GET | Gateway API |  | 2026-11-30 |
| M08-013 | [The Kubebuilder Book (Operators and CRDs)](https://book.kubebuilder.io/) | OK | 200 | HTTP GET | Introduction - The Kubebuilder Book |  | 2026-11-30 |
| M08-014 | [Amazon EKS Best Practices Guide](https://docs.aws.amazon.com/eks/latest/best-practices/introduction.html) | OK | 200 | HTTP GET | Amazon EKS Best Practices Guide - Amazon EKS |  | 2026-11-30 |
| M08-015 | [EKS Workshop](https://www.eksworkshop.com/) | OK | 200 | HTTP GET | Amazon EKS Workshop / Amazon EKS Workshop |  | 2026-11-30 |
| M08-016 | [AKS baseline architecture (Azure Architecture Center)](https://learn.microsoft.com/en-us/azure/architecture/reference-architectures/containers/aks/baseline-aks) | OK | 200 | HTTP GET | Baseline Architecture for an AKS Cluster - Azure Architecture Center / Microsoft Learn |  | 2026-11-30 |
| M08-017 | [Google Kubernetes Engine (GKE) documentation](https://docs.cloud.google.com/kubernetes-engine/docs) | OK | 200 | HTTP GET | Google Kubernetes Engine documentation  /  Google Kubernetes Engine (GKE)  /  Google Cloud Documentation |  | 2026-11-30 |
| M08-018 | [Kubernetes Goat](https://github.com/madhuakula/kubernetes-goat) | OK | 200 | GitHub API | madhuakula/kubernetes-goat (last commit 2026-04-16, 5969 stars) |  | 2026-11-30 |
| M08-019 | [Kubernetes Security Checklist (with Pod Security Standards)](https://kubernetes.io/docs/concepts/security/security-checklist/) | OK | 200 | HTTP GET | Security Checklist / Kubernetes |  | 2026-11-30 |
| M08-020 | [Kubernetes Tutorial for Beginners: Full Course in 4 Hours (TechWorld with Nana)](https://www.youtube.com/watch?v=X48VuDVv0do) | OK | 200 | YouTube oEmbed | Kubernetes Tutorial for Beginners [FULL COURSE in 4 Hours] |  | 2026-11-30 |
| M08-021 | [podinfo (sample Go microservice for Kubernetes)](https://github.com/stefanprodan/podinfo) | OK | 200 | GitHub API | stefanprodan/podinfo (last commit 2026-11-30, 6055 stars) |  | 2026-11-30 |
| M08-022 | [Online Boutique (microservices-demo)](https://github.com/GoogleCloudPlatform/microservices-demo) | OK | 200 | GitHub API | GoogleCloudPlatform/microservices-demo (last commit 2026-11-17, 21224 stars) |  | 2026-11-30 |
| M09-001 | [Terraform documentation](https://developer.hashicorp.com/terraform/docs) | OK | 200 | HTTP GET | Terraform overview / Terraform / HashiCorp Developer |  | 2026-11-30 |
| M09-002 | [HashiCorp Terraform tutorials](https://developer.hashicorp.com/terraform/tutorials) | OK | 200 | HTTP GET | Tutorials / Terraform / HashiCorp Developer |  | 2026-11-30 |
| M09-003 | [Terraform Best Practices (free e-book)](https://www.terraform-best-practices.com/) | OK | 200 | HTTP GET | Welcome / Terraform Best Practices |  | 2026-11-30 |
| M09-004 | [terraform-aws-modules (production-grade AWS modules)](https://github.com/terraform-aws-modules) | OK | 200 | GitHub API | terraform-aws-modules |  | 2026-11-30 |
| M09-005 | [OpenTofu documentation](https://opentofu.org/docs/) | OK | 200 | HTTP GET | Documentation / OpenTofu |  | 2026-11-30 |
| M09-006 | [Ansible documentation](https://docs.ansible.com/) | OK | 200 | HTTP GET | Ansible Community / Ansible documentation |  | 2026-11-30 |
| M09-007 | [Ansible for DevOps examples (Jeff Geerling)](https://github.com/geerlingguy/ansible-for-devops) | OK | 200 | GitHub API | geerlingguy/ansible-for-devops (last commit 2025-05-25, 9962 stars) |  | 2026-11-30 |
| M09-008 | [Red Hat Interactive Labs (Ansible, RHEL, OpenShift)](https://www.redhat.com/en/interactive-labs) | OK | 200 | HTTP GET | Interactive labs for hands-on practitioners / Red Hat |  | 2026-11-30 |
| M09-009 | [Pulumi documentation](https://www.pulumi.com/docs/) | OK | 200 | HTTP GET | Documentation / Pulumi Docs |  | 2026-11-30 |
| M09-010 | [AWS CloudFormation User Guide](https://docs.aws.amazon.com/AWSCloudFormation/latest/UserGuide/Welcome.html) | OK | 200 | HTTP GET | What is CloudFormation? - AWS CloudFormation |  | 2026-11-30 |
| M09-011 | [Fundamentals of Bicep (Microsoft Learn learning path)](https://learn.microsoft.com/en-us/training/paths/fundamentals-bicep/) | OK | 200 | HTTP GET | Fundamentals of Bicep - Training / Microsoft Learn |  | 2026-11-30 |
| M09-012 | [Chef Infra documentation](https://docs.chef.io/) | OK | 200 | HTTP GET | Chef Documentation |  | 2026-11-30 |
| M09-013 | [Puppet documentation](https://help.puppet.com/) | OK | 200 | HTTP GET | Puppet Documentation / Puppet Help |  | 2026-11-30 |
| M09-014 | [Salt Project documentation (Salt User Guide)](https://docs.saltproject.io/salt/user-guide/en/latest/index.html) | OK | 200 | HTTP GET | Salt User Guide — Salt user guide |  | 2026-11-30 |
| M09-015 | [Open Policy Agent (OPA) documentation](https://www.openpolicyagent.org/docs/) | OK | 200 | HTTP GET | Open Policy Agent (OPA) / Open Policy Agent |  | 2026-11-30 |
| M09-016 | [Terratest](https://terratest.gruntwork.io/) | OK | 200 | HTTP GET | Terratest / Automated tests for your infrastructure code. |  | 2026-11-30 |
| M09-017 | [OpenGitOps principles](https://opengitops.dev/) | OK | 200 | HTTP GET | Home / OpenGitOps |  | 2026-11-30 |
| M09-018 | [Argo CD documentation](https://argo-cd.readthedocs.io/en/stable/) | OK | 200 | HTTP GET | Argo CD - Declarative GitOps CD for Kubernetes |  | 2026-11-30 |
| M09-019 | [Flux documentation](https://fluxcd.io/flux/) | OK | 200 | HTTP GET | Flux Documentation / Flux |  | 2026-11-30 |
| M09-020 | [DevOps Directive Terraform Course](https://github.com/sidpalas/devops-directive-terraform-course) | OK | 200 | GitHub API | sidpalas/devops-directive-terraform-course (last commit 2024-06-14, 1506 stars) |  | 2026-11-30 |
| M10-001 | [AWS Documentation](https://docs.aws.amazon.com/) | OK | 200 | HTTP GET |  |  | 2026-11-30 |
| M10-002 | [AWS Skill Builder](https://skillbuilder.aws/) | OK | 200 | HTTP GET | AWS Skill Builder |  | 2026-11-30 |
| M10-003 | [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) | OK | 200 | HTTP GET | AWS Well-Architected Framework - AWS Well-Architected Framework | https://docs.aws.amazon.com/wellarchitected/latest/framework/framework.html | 2026-11-30 |
| M10-004 | [AWS Workshops (AWS Builder Center)](https://builder.aws.com/build/workshops) | OK | 200 | HTTP GET | Workshops / Build / AWS Builder Center |  | 2026-11-30 |
| M10-005 | [The Amazon Builders' Library](https://builder.aws.com/learn/topics/builders-library) | OK | 200 | HTTP GET | Builders Library / Topics / Learn / AWS Builder Center |  | 2026-11-30 |
| M10-006 | [AWS Free Tier](https://aws.amazon.com/free/) | OK | 200 | HTTP GET | Free Cloud Computing Services - AWS Free Tier |  | 2026-11-30 |
| M10-007 | [AWS Certified Cloud Practitioner Certification Course (freeCodeCamp, Andrew Brown)](https://www.youtube.com/watch?v=NhDYbskXRgc) | OK | 200 | YouTube oEmbed | AWS Certified Cloud Practitioner Certification Course (CLF-C02) - Pass the Exam! |  | 2026-11-30 |
| M11-001 | [Microsoft Azure documentation](https://learn.microsoft.com/en-us/azure/) | OK | 200 | HTTP GET | Azure documentation / Microsoft Learn |  | 2026-11-30 |
| M11-002 | [Azure Fundamentals: Describe cloud concepts (Microsoft Learn, AZ-900 path)](https://learn.microsoft.com/en-us/training/paths/microsoft-azure-fundamentals-describe-cloud-concepts/) | OK | 200 | HTTP GET | Introduction to Cloud Infrastructure: Describe Cloud Concepts - Training / Microsoft Learn |  | 2026-11-30 |
| M11-003 | [Azure Administrator Associate (AZ-104) certification page and free learning paths](https://learn.microsoft.com/en-us/credentials/certifications/azure-administrator/) | OK | 200 | HTTP GET | Microsoft Certified: Azure Administrator Associate - Certifications / Microsoft Learn |  | 2026-11-30 |
| M11-004 | [Azure Architecture Center (incl. Cloud Design Patterns)](https://learn.microsoft.com/en-us/azure/architecture/) | OK | 200 | HTTP GET | Azure Architecture Center |  | 2026-11-30 |
| M11-005 | [Azure Well-Architected Framework](https://learn.microsoft.com/en-us/azure/well-architected/) | OK | 200 | HTTP GET | Azure Well-Architected Framework - Microsoft Azure Well-Architected Framework / Microsoft Learn |  | 2026-11-30 |
| M11-006 | [Microsoft Cloud Adoption Framework for Azure](https://learn.microsoft.com/en-us/azure/cloud-adoption-framework/) | OK | 200 | HTTP GET | Cloud Adoption Framework for Microsoft - Cloud Adoption Framework / Microsoft Learn |  | 2026-11-30 |
| M11-007 | [Azure DevOps documentation](https://learn.microsoft.com/en-us/azure/devops/) | OK | 200 | HTTP GET | Azure DevOps documentation / Microsoft Learn | https://learn.microsoft.com/en-us/azure/devops/?view=azure-devops | 2026-11-30 |
| M11-008 | [Azure for Students (and Azure free account)](https://azure.microsoft.com/en-us/free/students/) | OK | 200 | HTTP GET | Azure for Students / Microsoft Azure |  | 2026-11-30 |
| M12-001 | [Google Cloud documentation](https://docs.cloud.google.com/docs) | OK | 200 | HTTP GET | Google Cloud Documentation |  | 2026-11-30 |
| M12-002 | [Google Skills (formerly Google Cloud Skills Boost)](https://www.skills.google/) | OK | 200 | HTTP GET | Google Skills |  | 2026-11-30 |
| M12-003 | [Google Cloud Architecture Center (incl. Well-Architected Framework)](https://docs.cloud.google.com/architecture) | OK | 200 | HTTP GET | Cloud Architecture Guidance and Topologies  /  Cloud Architecture Center  /  Google Cloud Documentation |  | 2026-11-30 |
| M12-004 | [Google Cloud Free Program](https://cloud.google.com/free) | OK | 200 | HTTP GET | Free Trial and Free Tier Services and Products / Google Cloud |  | 2026-11-30 |
| M12-005 | [Cloud Run documentation](https://docs.cloud.google.com/run/docs) | OK | 200 | HTTP GET | Cloud Run documentation  /  Google Cloud Documentation |  | 2026-11-30 |
| M13-001 | [OWASP Top 10 (web application security risks)](https://top10.owasp.org/) | OK | 200 | HTTP GET | OWASP Top 10 |  | 2026-11-30 |
| M13-002 | [OWASP API Security Top 10](https://api-security.owasp.org/) | OK | 200 | HTTP GET | OWASP API Security Top 10 - OWASP API Security Top 10 |  | 2026-11-30 |
| M13-003 | [OWASP Cheat Sheet Series](https://cheatsheetseries.owasp.org/) | OK | 200 | HTTP GET | Introduction - OWASP Cheat Sheet Series |  | 2026-11-30 |
| M13-004 | [NIST Secure Software Development Framework (SSDF, SP 800-218)](https://csrc.nist.gov/projects/ssdf) | OK | 200 | HTTP GET | Secure Software Development Framework / CSRC |  | 2026-11-30 |
| M13-005 | [NIST SP 800-207: Zero Trust Architecture](https://csrc.nist.gov/pubs/sp/800/207/final) | OK | 200 | HTTP GET | SP 800-207, Zero Trust Architecture / CSRC |  | 2026-11-30 |
| M13-006 | [CIS Benchmarks](https://www.cisecurity.org/cis-benchmarks) | OK | 200 | HTTP GET | CIS Benchmarks® |  | 2026-11-30 |
| M13-007 | [SLSA: Supply-chain Levels for Software Artifacts](https://slsa.dev/) | OK | 200 | HTTP GET | SLSA • Supply-chain Levels for Software Artifacts |  | 2026-11-30 |
| M13-008 | [Sigstore documentation (cosign, Fulcio, Rekor)](https://docs.sigstore.dev/) | OK | 200 | HTTP GET | Overview - Sigstore |  | 2026-11-30 |
| M13-009 | [CycloneDX SBOM standard](https://cyclonedx.org/) | OK | 200 | HTTP GET | CycloneDX Bill of Materials Standard / CycloneDX |  | 2026-11-30 |
| M13-010 | [Developing Secure Software (LFD121)](https://training.linuxfoundation.org/training/developing-secure-software-lfd121/) | OK | 200 | HTTP GET | Developing Secure Software (LFD121) - Linux Foundation - Education |  | 2026-11-30 |
| M13-011 | [OWASP Juice Shop](https://owasp.org/projects/juice-shop) | OK | 200 | HTTP GET | OWASP Juice Shop - Insecure Web Application for Security Training / OWASP Foundation |  | 2026-11-30 |
| M13-012 | [PortSwigger Web Security Academy](https://portswigger.net/web-security) | OK | 200 | HTTP GET | Web Security Academy: Free Online Training from PortSwigger |  | 2026-11-30 |
| M13-013 | [flAWS and flAWS 2 (AWS security challenges)](http://flaws.cloud/) | OK | 200 | HTTP GET | flAWS |  | 2026-11-30 |
| M13-014 | [SonarQube documentation (Server, Community Build, Cloud)](https://docs.sonarsource.com/) | OK | 200 | HTTP GET | Home / Sonar Documentation |  | 2026-11-30 |
| M13-015 | [Gitleaks (secret scanning)](https://github.com/gitleaks/gitleaks) | OK | 200 | GitHub API | gitleaks/gitleaks (last commit 2026-11-25, 31442 stars) |  | 2026-11-30 |
| M13-016 | [Trivy documentation](https://trivy.dev/) | OK | 200 | HTTP GET | Trivy |  | 2026-11-30 |
| M13-017 | [Checkov documentation](https://www.checkov.io/) | OK | 200 | HTTP GET | checkov |  | 2026-11-30 |
| M13-018 | [Semgrep documentation](https://docs.semgrep.dev/) | OK | 200 | HTTP GET | Semgrep Docs - Semgrep |  | 2026-11-30 |
| M13-019 | [ZAP (Zed Attack Proxy) documentation](https://www.zaproxy.org/docs/) | OK | 200 | HTTP GET | ZAP – Documentation |  | 2026-11-30 |
| M13-020 | [Snyk Learn](https://learn.snyk.io/) | OK | 200 | HTTP GET | Snyk Learn / Interactive Secure Development Lessons |  | 2026-11-30 |
| M13-021 | [OWASP Dependency-Check](https://owasp.org/projects/dependency-check) | OK | 200 | HTTP GET | OWASP Dependency-Check / OWASP Foundation |  | 2026-11-30 |
| M13-022 | [Falco documentation](https://falco.org/docs/) | OK | 200 | HTTP GET | The Falco Project / Falco |  | 2026-11-30 |
| M13-023 | [HashiCorp Vault documentation and tutorials](https://developer.hashicorp.com/vault/docs) | OK | 200 | HTTP GET | Vault product documentation / Vault / HashiCorp Developer |  | 2026-11-30 |
| M13-024 | [Kyverno documentation and policy library](https://kyverno.io/docs/) | OK | 200 | HTTP GET | Introduction / Kyverno | https://kyverno.io/docs/introduction/ | 2026-11-30 |
| M13-025 | [Everything you should know about certificates and PKI but are too afraid to ask](https://smallstep.com/blog/everything-pki/) | OK | 200 | HTTP GET | Everything you should know about certificates and PKI but are too afraid to ask |  | 2026-11-30 |
| M13-026 | [Wazuh documentation (open-source SIEM/XDR)](https://documentation.wazuh.com/current/) | OK | 200 | HTTP GET | Wazuh documentation |  | 2026-11-30 |
| M14-001 | [Prometheus documentation](https://prometheus.io/docs/introduction/overview/) | OK | 200 | HTTP GET | Overview / Prometheus |  | 2026-11-30 |
| M14-002 | [Grafana documentation and tutorials](https://grafana.com/docs/grafana/latest/) | OK | 200 | HTTP GET | Grafana OSS and Enterprise / Grafana documentation |  | 2026-11-30 |
| M14-003 | [Grafana Loki documentation](https://grafana.com/docs/loki/latest/) | OK | 200 | HTTP GET | Grafana Loki / Grafana Loki documentation |  | 2026-11-30 |
| M14-004 | [OpenTelemetry documentation](https://opentelemetry.io/docs/) | OK | 200 | HTTP GET | Documentation / OpenTelemetry |  | 2026-11-30 |
| M14-005 | [OpenTelemetry Demo (Astronomy Shop)](https://github.com/open-telemetry/opentelemetry-demo) | OK | 200 | GitHub API | open-telemetry/opentelemetry-demo (last commit 2026-11-30, 3478 stars) |  | 2026-11-30 |
| M14-006 | [Jaeger documentation](https://www.jaegertracing.io/docs/) | OK | 200 | HTTP GET | Documentation / Jaeger |  | 2026-11-30 |
| M14-007 | [Elastic documentation (Elasticsearch, Kibana, Elastic Stack)](https://www.elastic.co/docs) | OK | 200 | HTTP GET | Elastic Docs |  | 2026-11-30 |
| M14-008 | [OpenSearch documentation](https://docs.opensearch.org/latest/) | OK | 200 | HTTP GET | OpenSearch documentation and user guides / OpenSearch Documentation |  | 2026-11-30 |
| M14-009 | [Splunk free training (Splunk Education)](https://www.splunk.com/en_us/training/free-courses/overview.html) | OK | 200 | HTTP GET | Free Training Courses / Splunk |  | 2026-11-30 |
| M14-010 | [New Relic documentation](https://docs.newrelic.com/) | OK | 200 | HTTP GET | New Relic Documentation |  | 2026-11-30 |
| M14-011 | [kube-prometheus (Prometheus Operator stack for Kubernetes)](https://github.com/prometheus-operator/kube-prometheus) | OK | 200 | GitHub API | prometheus-operator/kube-prometheus (last commit 2026-11-23, 7766 stars) |  | 2026-11-30 |
| M14-012 | [Dapper, a Large-Scale Distributed Systems Tracing Infrastructure](https://research.google/pubs/dapper-a-large-scale-distributed-systems-tracing-infrastructure/) | OK | 200 | HTTP GET | Dapper, a Large-Scale Distributed Systems Tracing Infrastructure |  | 2026-11-30 |
| M14-013 | [Observability Engineering, 2nd Edition (free e-book offered by Honeycomb)](https://www.honeycomb.io/observability-engineering-oreilly-book) | OK | 200 | HTTP GET | Honeycomb’s O’Reilly Book Observability Engineering, 2nd Ed. |  | 2026-11-30 |
| M14-014 | [Awesome Prometheus Alerts](https://samber.github.io/awesome-prometheus-alerts/) | OK | 200 | HTTP GET | Awesome Prometheus Alerts / Copy-pasteable Prometheus alerting rules |  | 2026-11-30 |
| M15-001 | [Site Reliability Engineering (the Google SRE book)](https://sre.google/sre-book/table-of-contents/) | OK | 200 | HTTP GET | Google SRE - Site reliability engineering book Google index |  | 2026-11-30 |
| M15-002 | [The Site Reliability Workbook](https://sre.google/workbook/table-of-contents/) | OK | 200 | HTTP GET | Google SRE - SRE workbook table of content |  | 2026-11-30 |
| M15-003 | [Building Secure and Reliable Systems](https://google.github.io/building-secure-and-reliable-systems/raw/toc.html) | OK | 200 | HTTP GET | Building Secure and Reliable Systems |  | 2026-11-30 |
| M15-004 | [Introduction to DevOps and Site Reliability Engineering (LFS162)](https://training.linuxfoundation.org/training/introduction-to-devops-and-site-reliability-engineering-lfs162/) | OK | 200 | HTTP GET | Introduction to DevOps and Site Reliability Engineering (LFS162) - Linux Foundation - Education |  | 2026-11-30 |
| M15-005 | [The Art of SLOs (Google workshop materials)](https://sre.google/resources/practices-and-processes/art-of-slos/) | OK | 200 | HTTP GET | Google SRE - Art of slo / customer reliability engineering |  | 2026-11-30 |
| M15-006 | [PagerDuty Incident Response Guide](https://docs.pagerduty.com/ops-guides/incident-response-guide) | OK | 200 | HTTP GET | Incident Response Guide / PagerDuty Docs |  | 2026-11-30 |
| M15-007 | [Post-mortems collection (Dan Luu)](https://github.com/danluu/post-mortems) | OK | 200 | GitHub API | danluu/post-mortems (last commit 2026-08-31, 12768 stars) |  | 2026-11-30 |
| M15-008 | [How Complex Systems Fail (Richard I. Cook)](https://how.complexsystems.fail/) | OK | 200 | HTTP GET | How Complex Systems Fail |  | 2026-11-30 |
| M15-009 | [Principles of Chaos Engineering](https://principlesofchaos.org/) | OK | 200 | HTTP GET | PRINCIPLES OF CHAOS ENGINEERING - Principles of chaos engineering |  | 2026-11-30 |
| M15-010 | [Chaos Mesh documentation](https://chaos-mesh.org/docs/) | OK | 200 | HTTP GET | Chaos Mesh Overview / Chaos Mesh |  | 2026-11-30 |
| M15-011 | [Grafana k6 documentation (load testing)](https://grafana.com/docs/k6/latest/) | OK | 200 | HTTP GET | Grafana k6 / Grafana k6 documentation |  | 2026-11-30 |
| M15-012 | [School of SRE (LinkedIn)](https://linkedin.github.io/school-of-sre/) | OK | 200 | HTTP GET | School Of SRE |  | 2026-11-30 |
| M16-001 | [CNCF Platforms White Paper](https://tag-app-delivery.cncf.io/whitepapers/platforms/) | OK | 200 | HTTP GET | CNCF Platforms White Paper / CNCF TAG App Delivery |  | 2026-11-30 |
| M16-002 | [CNCF Platform Engineering Maturity Model](https://tag-app-delivery.cncf.io/whitepapers/platform-eng-maturity-model/) | OK | 200 | HTTP GET | Platform Engineering Maturity Model / CNCF TAG App Delivery |  | 2026-11-30 |
| M16-003 | [Backstage documentation](https://backstage.io/docs/overview/what-is-backstage) | OK | 200 | HTTP GET | What is Backstage? / Backstage Software Catalog and Developer Platform |  | 2026-11-30 |
| M16-004 | [PlatformEngineering.org (community, blog and resources)](https://platformengineering.org/) | OK | 200 | HTTP GET | The global home for Platform Engineers |  | 2026-11-30 |
| M16-005 | [Team Topologies (key concepts)](https://teamtopologies.com/key-concepts) | OK | 200 | HTTP GET | Key concepts and practices for applying a Team Topologies approach to team-of-teams org design — Team Topologi |  | 2026-11-30 |
| M16-006 | [What I Talk About When I Talk About Platforms (Evan Bottcher)](https://martinfowler.com/articles/talk-about-platforms.html) | OK | 200 | HTTP GET | What I Talk About When I Talk About Platforms |  | 2026-11-30 |
| M16-007 | [Platform Engineering on Kubernetes: companion repository (Mauricio Salatino)](https://github.com/salaboy/platforms-on-k8s) | OK | 200 | GitHub API | salaboy/platforms-on-k8s (last commit 2026-04-02, 345 stars) |  | 2026-11-30 |
| M16-008 | [Crossplane documentation](https://docs.crossplane.io/latest/) | OK | 200 | HTTP GET | Welcome · Crossplane v2.5 |  | 2026-11-30 |
| M17-001 | [Active Directory Domain Services overview](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/get-started/virtual-dc/active-directory-domain-services-overview) | OK | 200 | HTTP GET | Active Directory Domain Services overview / Microsoft Learn |  | 2026-11-30 |
| M17-002 | [Hyper-V on Windows Server documentation](https://learn.microsoft.com/en-us/windows-server/virtualization/hyper-v/) | OK | 200 | HTTP GET | Hyper-V documentation / Microsoft Learn |  | 2026-11-30 |
| M17-003 | [VMware Hands-on Labs](https://labs.hol.vmware.com/HOL) | OK | 200 | HTTP GET | VMware Lab Platform |  | 2026-11-30 |
| M17-004 | [Proxmox VE documentation](https://pve.proxmox.com/wiki/Main_Page) | OK | 200 | HTTP GET | Proxmox VE |  | 2026-11-30 |
| M17-005 | [ClusterLabs Pacemaker documentation (incl. Clusters from Scratch)](https://clusterlabs.org/projects/pacemaker/doc/) | OK | 200 | HTTP GET | Pacemaker documentation · ClusterLabs |  | 2026-11-30 |
| M17-006 | [Velero documentation (Kubernetes backup and restore)](https://velero.io/docs/) | OK | 200 | HTTP GET | Velero Docs - Overview | https://velero.io/docs/v1.19/ | 2026-11-30 |
| M18-001 | [MIT 6.5840 (formerly 6.824): Distributed Systems](https://pdos.csail.mit.edu/6.824/) | OK | 200 | HTTP GET | 6.5840 Home Page: Spring 2026 |  | 2026-11-30 |
| M18-002 | [Distributed Systems lecture notes (Martin Kleppmann, University of Cambridge)](https://www.cl.cam.ac.uk/teaching/2122/ConcDisSys/dist-sys-notes.pdf) | OK | 200 | HTTP GET | (PDF document) |  | 2026-11-30 |
| M18-003 | [Dynamo: Amazon's Highly Available Key-value Store (SOSP 2007)](https://www.allthingsdistributed.com/files/amazon-dynamo-sosp2007.pdf) | OK | 200 | HTTP GET | (PDF document) |  | 2026-11-30 |
| M18-004 | [The Raft Consensus Algorithm (paper, visualisation and resources)](https://raft.github.io/) | OK | 200 | HTTP GET | Raft Consensus Algorithm |  | 2026-11-30 |
| M18-005 | [The System Design Primer](https://github.com/donnemartin/system-design-primer) | OK | 200 | GitHub API | donnemartin/system-design-primer (last commit 2026-09-15, 379814 stars) |  | 2026-11-30 |
| M18-006 | [Microservice Architecture patterns (microservices.io)](https://microservices.io/patterns/) | OK | 200 | HTTP GET | A pattern language for microservices |  | 2026-11-30 |
| M18-007 | [Apache Kafka documentation](https://kafka.apache.org/documentation/) | OK | 200 | HTTP GET | Documentation Redirect / Apache Kafka |  | 2026-11-30 |
| M18-008 | [RabbitMQ tutorials and documentation](https://www.rabbitmq.com/tutorials) | OK | 200 | HTTP GET | RabbitMQ Tutorials / RabbitMQ |  | 2026-11-30 |
| M18-009 | [Redis documentation](https://redis.io/docs/latest/) | OK | 200 | HTTP GET | Docs |  | 2026-11-30 |
| M18-010 | [Istio documentation](https://istio.io/latest/docs/) | OK | 200 | HTTP GET | Istio / Documentation |  | 2026-11-30 |
| M18-011 | [Linkerd documentation](https://linkerd.io/docs/overview/) | OK | 200 | HTTP GET | Overview / Linkerd |  | 2026-11-30 |
| M18-012 | [PostgreSQL documentation](https://www.postgresql.org/docs/current/) | OK | 200 | HTTP GET | PostgreSQL: Documentation: 19: PostgreSQL 19.0 Documentation |  | 2026-11-30 |
| M18-013 | [MongoDB University (free courses)](https://learn.mongodb.com/) | OK | 200 | HTTP GET | MongoDB Courses and Trainings / MongoDB University |  | 2026-11-30 |
| M19-001 | [FinOps Framework (FinOps Foundation)](https://www.finops.org/framework/) | OK | 200 | HTTP GET | FinOps Framework Overview |  | 2026-11-30 |
| M19-002 | [Introduction to FinOps (free course, FinOps Foundation)](https://learn.finops.org/introduction-to-finops) | OK | 200 | HTTP GET | Introduction to FinOps |  | 2026-11-30 |
| M19-003 | [OpenCost](https://opencost.io/) | OK | 200 | HTTP GET | OpenCost — open source cost monitoring for cloud native environments |  | 2026-11-30 |
| M19-004 | [Infracost](https://www.infracost.io/docs/) | OK | 200 | HTTP GET | Get started / Infracost |  | 2026-11-30 |
| M20-001 | [DORA capabilities catalog and metrics](https://dora.dev/capabilities/) | OK | 200 | HTTP GET | DORA / Capabilities: Catalog |  | 2026-11-30 |
| M20-002 | [DORA research programme and annual reports](https://dora.dev/research/) | OK | 200 | HTTP GET | DORA / Research |  | 2026-11-30 |
| M20-003 | [AWS Operational Readiness Reviews (ORR)](https://docs.aws.amazon.com/wellarchitected/latest/operational-readiness-reviews/wa-operational-readiness-reviews.html) | OK | 200 | HTTP GET | Operational Readiness Reviews (ORR) - Operational Readiness Reviews (ORR) |  | 2026-11-30 |
| M20-004 | [Run Book template (Skelton Thatcher)](https://github.com/SkeltonThatcher/run-book-template) | OK | 200 | GitHub API | SkeltonThatcher/run-book-template (last commit 2019-08-21, 744 stars) |  | 2026-11-30 |
| M20-005 | [Disaster Recovery of Workloads on AWS: Recovery in the Cloud](https://docs.aws.amazon.com/whitepapers/latest/disaster-recovery-workloads-on-aws/disaster-recovery-workloads-on-aws.html) | OK | 200 | HTTP GET | Disaster Recovery of Workloads on AWS: Recovery in the Cloud - Disaster Recovery of Workloads on AWS: Recovery |  | 2026-11-30 |
| M20-006 | [Prowler (open-source cloud security auditing)](https://github.com/prowler-cloud/prowler) | OK | 200 | GitHub API | prowler-cloud/prowler (last commit 2026-11-30, 15351 stars) |  | 2026-11-30 |
| M21-001 | [KodeKloud Engineer (real-world DevOps task simulator)](https://engineer.kodekloud.com/) | OK | 200 | HTTP GET | KodeKloud Engineer / Real Project Tasks on Real Systems |  | 2026-11-30 |
| M22-001 | [The Cloud Resume Challenge](https://cloudresumechallenge.dev/) | OK | 200 | HTTP GET | The Cloud Resume Challenge |  | 2026-11-30 |
| M24-001 | [Netflix TechBlog](https://netflixtechblog.com/) | OK |  | Search-index corroboration (automated TLS chain validation failed) | Netflix TechBlog |  | 2026-11-11 |
| M24-002 | [The Cloudflare Blog (incl. detailed outage postmortems)](https://blog.cloudflare.com/) | OK | 200 | HTTP GET | Cloudflare Blog |  | 2026-11-30 |
| M24-003 | [How We Use Golden Paths to Solve Fragmentation in Our Software Ecosystem (Spotify)](https://engineering.atspotify.com/2020/08/how-we-use-golden-paths-to-solve-fragmentation-in-our-software-ecosystem/) | OK | 200 | HTTP GET | How We Use Golden Paths to Solve Fragmentation in Our Software Ecosystem / Spotify Engineering |  | 2026-11-30 |
| M24-004 | [The GitHub Blog: Engineering](https://github.blog/engineering/) | OK | 200 | HTTP GET | The latest from GitHub's engineering team - The GitHub Blog |  | 2026-11-30 |
| M24-005 | [Engineering at Meta](https://engineering.fb.com/) | OK | 200 | HTTP GET | Engineering at Meta - Engineering at Meta Blog |  | 2026-11-30 |
| M24-006 | [Google Cloud Blog (incl. SRE and DevOps posts)](https://cloud.google.com/blog) | OK | 200 | HTTP GET | Google Cloud Blog / News, Features and Announcements |  | 2026-11-30 |
| M24-007 | [AWS Architecture Blog](https://aws.amazon.com/blogs/architecture/) | OK | 200 | HTTP GET | AWS Architecture Blog |  | 2026-11-30 |
| M24-008 | [Zerodha Tech Blog](https://zerodha.tech/blog/) | OK | 200 | HTTP GET | Blogs - Zerodha Tech Blog |  | 2026-11-30 |
| M24-009 | [How They SRE](https://github.com/upgundecha/howtheysre) | OK | 200 | GitHub API | upgundecha/howtheysre (last commit 2026-09-30, 9851 stars) |  | 2026-11-30 |
| M24-010 | [USENIX SREcon conference talks](https://www.usenix.org/conference/srecon) | OK | 200 | HTTP GET | SREcon / USENIX |  | 2026-11-30 |
| M24-011 | [CNCF YouTube channel (KubeCon + CloudNativeCon talks)](https://www.youtube.com/@cncf) | OK | 200 | HTTP GET (YouTube channel) | CNCF [Cloud Native Computing Foundation] - YouTube |  | 2026-11-30 |
| M24-012 | [Uber Engineering Blog](https://www.uber.com/blog/engineering/) | OK | 200 | HTTP GET | Engineering / Uber Blog | https://www.uber.com/us/en/blog/engineering/ | 2026-11-30 |
| M25-001 | [DevOps Exercises (interview questions and exercises)](https://github.com/bregman-arie/devops-exercises) | OK | 200 | GitHub API | bregman-arie/devops-exercises (last commit 2025-12-27, 87019 stars) |  | 2026-11-30 |
| M25-002 | [Tech Interview Handbook](https://www.techinterviewhandbook.org/) | OK | 200 | HTTP GET | Technical Interview Guide for Busy Engineers / Tech Interview Handbook |  | 2026-11-30 |
| M26-001 | [roadmap.sh DevOps Roadmap (with project ideas)](https://roadmap.sh/devops) | OK | 200 | HTTP GET | DevOps Roadmap: Learn to become a DevOps Engineer or SRE |  | 2026-11-30 |
| M26-002 | [90DaysOfDevOps](https://github.com/MichaelCade/90DaysOfDevOps) | OK | 200 | GitHub API | MichaelCade/90DaysOfDevOps (last commit 2026-06-24, 30966 stars) |  | 2026-11-30 |
| M27-001 | [CNCF certification curricula (KCNA, CKA, CKAD, CKS, KCSA and more)](https://github.com/cncf/curriculum) | OK | 200 | GitHub API | cncf/curriculum (last commit 2026-11-12, 6895 stars) |  | 2026-11-30 |

## Supporting links inside notes

- https://github.com/koalaman/shellcheck - OK
- https://wiki.wireshark.org/SampleCaptures - OK
- https://nginx.org/en/docs/beginners_guide.html - OK
- https://play.jqlang.org/ - OK
- https://docs.github.com/en/get-started/using-github/github-flow - OK
- https://martinfowler.com/bliki/CanaryRelease.html - OK
- https://minikube.sigs.k8s.io/docs/ - OK
- https://kubectl.docs.kubernetes.io/references/kustomize/ - OK
- https://developer.hashicorp.com/terraform/language/tests - OK
- https://registry.terraform.io/ - OK
- https://docs.aws.amazon.com/cdk/v2/guide/home.html - OK
- https://learn.microsoft.com/en-us/azure/azure-resource-manager/bicep/ - OK
- https://docs.saltproject.io/en/latest/contents.html - OK
- https://play.openpolicyagent.org/ - OK
- https://open-policy-agent.github.io/gatekeeper/website/docs/ - OK
- https://www.conftest.dev/ - OK
- https://github.com/argoproj/argocd-example-apps - OK
- https://github.com/fluxcd/flux2-kustomize-helm-example - OK
- https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html - OK
- https://docs.aws.amazon.com/vpc/latest/userguide/what-is-amazon-vpc.html - OK
- https://learn.microsoft.com/en-us/entra/ - OK
- https://learn.microsoft.com/en-us/azure/governance/policy/ - OK
- https://learn.microsoft.com/en-us/azure/architecture/patterns/ - OK
- https://cloud.google.com/docs/get-started/aws-azure-gcp-service-comparison - OK
- https://cloud.google.com/architecture/framework - OK
- https://cloud.google.com/architecture/hybrid-multicloud-patterns - OK
- https://github.com/aquasecurity/kube-bench - OK
- https://spdx.dev/ - OK
- https://pwning.owasp-juice.shop/ - OK
- http://flaws2.cloud/ - OK
- https://www.zaproxy.org/docs/docker/ - OK
- https://github.com/dependency-check/DependencyCheck - OK
- https://developer.hashicorp.com/vault/tutorials - OK
- https://openbao.org/ - OK
- https://kyverno.io/policies/ - OK
- https://cert-manager.io/docs/ - OK
- https://promlabs.com/promql-cheat-sheet/ - OK
- https://grafana.com/tutorials/ - OK
- https://play.grafana.org/ - OK
- https://www.elastic.co/training/free - OK
- https://github.com/prometheus-community/helm-charts - OK
- https://sre.google/books/ - OK
- https://postmortems.pagerduty.com/ - OK
- https://demo.backstage.io/ - OK
- https://developer.confluent.io/courses/ - OK
- https://valkey.io/ - OK
- https://focus.finops.org/ - OK
- https://blog.cloudflare.com/tag/post-mortem/ - OK
- https://engineering.atspotify.com/ - OK
- https://roadmap.sh/devops/projects - OK
