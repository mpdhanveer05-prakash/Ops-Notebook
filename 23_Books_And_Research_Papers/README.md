# Books & Research Papers

> 23 books, papers and whitepapers · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

Only legally free copies or official pages are linked; paid books are clearly flagged and have free alternatives noted.

## Books

| ID | Resource | Publisher | Level | Cost | Why |
|---|---|---|---|---|---|
| M02-005 | [The Linux Command Line (William Shotts)](https://linuxcommand.org/) | William Shotts (LinuxCommand.org) | Beginner | Free | Classic beginner-friendly book, legally free to download under Creative Commons |
| M04-002 | [Automate the Boring Stuff with Python](https://automatetheboringstuff.com/) | Al Sweigart | Beginner | Free | Free online book focused on practical automation, the way DevOps engineers actually use Python |
| M05-001 | [Pro Git (book)](https://git-scm.com/book/en/v2) | Scott Chacon & Ben Straub (git-scm.com) | Beginner-Intermediate | Free | The official, free Git book; the standard reference for understanding how Git really works |
| M01-003 | [Operating Systems: Three Easy Pieces (OSTEP)](https://pages.cs.wisc.edu/~remzi/OSTEP/) | Remzi & Andrea Arpaci-Dusseau (University of Wisconsin-Madison) | Beginner-Intermediate | Free | Free, clear, widely used university OS textbook that explains why Linux behaves as it does (memory, I/O, locks) |
| M03-001 | [Computer Networks: A Systems Approach](https://book.systemsapproach.org/) | Larry Peterson & Bruce Davie (Systems Approach) | Beginner-Intermediate | Free | Free, open-source edition of a classic networking textbook, continually updated by its authors |
| M08-008 | [Kubernetes Patterns, 2nd Edition (free e-book)](https://www.redhat.com/rhdc/managed-files/cl-oreilly-kubernetes-patterns-ebook-399085-202306-en.pdf) | Bilgin Ibryam & Roland Huß (O'Reilly); complimentary copy hosted by Red Hat | Intermediate-Advanced | Free | Respected O'Reilly book offered free by Red Hat; bridges Kubernetes objects and application architecture |
| M09-003 | [Terraform Best Practices (free e-book)](https://www.terraform-best-practices.com/) | Anton Babenko (community) | Intermediate-Advanced | Free | Free community guide by the maintainer of terraform-aws-modules, reflecting real large-scale practice |
| M15-001 | [Site Reliability Engineering (the Google SRE book)](https://sre.google/sre-book/table-of-contents/) | Google (Beyer, Jones, Petoff & Murphy; O'Reilly) | Intermediate-Advanced | Free | The founding text of SRE, free to read online; most SRE interviews assume familiarity with it |
| M18-002 | [Distributed Systems lecture notes (Martin Kleppmann, University of Cambridge)](https://www.cl.cam.ac.uk/teaching/2122/ConcDisSys/dist-sys-notes.pdf) | Martin Kleppmann (University of Cambridge) | Intermediate-Advanced | Free | Free, accessible lecture notes from the author of Designing Data-Intensive Applications (lecture videos also free) |
| M14-012 | [Observability Engineering, 2nd Edition (free e-book offered by Honeycomb)](https://www.honeycomb.io/observability-engineering-oreilly-book) | Charity Majors, Liz Fong-Jones & George Miranda (O'Reilly), via Honeycomb | Intermediate-Advanced | Free (registration required) | Influential book that defines modern observability practice; free download sponsored by Honeycomb |
| M15-002 | [The Site Reliability Workbook](https://sre.google/workbook/table-of-contents/) | Google (O'Reilly) | Intermediate-Advanced | Free | Practical companion to the SRE book with worked examples and case studies from multiple companies |
| M15-003 | [Building Secure and Reliable Systems](https://google.github.io/building-secure-and-reliable-systems/raw/toc.html) | Google (O'Reilly) | Advanced | Free | Free Google book bridging SRE and security; ideal for DevSecOps and senior SRE growth |
| M08-013 | [The Kubebuilder Book (Operators and CRDs)](https://book.kubebuilder.io/) | Kubernetes SIG API Machinery | Advanced | Free | Official tutorial-style book for extending Kubernetes, a core platform-engineering skill |
| M16-005 | [Team Topologies (key concepts)](https://teamtopologies.com/key-concepts) | Matthew Skelton & Manuel Pais | Intermediate-Advanced | Paid | The organisational model most platform teams cite; often discussed in senior interviews |

## Research papers & whitepapers

| ID | Resource | Publisher | Level | Cost | Why |
|---|---|---|---|---|---|
| M16-001 | [CNCF Platforms White Paper](https://tag-app-delivery.cncf.io/whitepapers/platforms/) | CNCF TAG App Delivery | Intermediate | Free | Vendor-neutral CNCF definition of platform engineering; the shared vocabulary for platform teams |
| M13-005 | [NIST SP 800-207: Zero Trust Architecture](https://csrc.nist.gov/pubs/sp/800/207/final) | NIST | Intermediate-Advanced | Free | The authoritative definition of Zero Trust architecture used by governments and vendors alike |
| M15-008 | [How Complex Systems Fail (Richard I. Cook)](https://how.complexsystems.fail/) | Richard I. Cook, MD | Intermediate-Advanced | Free | Short classic essay that shaped blameless postmortems and resilience engineering |
| M20-005 | [Disaster Recovery of Workloads on AWS: Recovery in the Cloud](https://docs.aws.amazon.com/whitepapers/latest/disaster-recovery-workloads-on-aws/disaster-recovery-workloads-on-aws.html) | Amazon Web Services | Intermediate-Advanced | Free | Clear, widely referenced explanation of DR strategies that applies to any cloud |
| M10-005 | [The Amazon Builders' Library](https://builder.aws.com/learn/topics/builders-library) | Amazon Web Services | Advanced | Free | Rare first-hand articles by Amazon's senior engineers on how they build and operate reliable systems |
| M14-011 | [Dapper, a Large-Scale Distributed Systems Tracing Infrastructure](https://research.google/pubs/dapper-a-large-scale-distributed-systems-tracing-infrastructure/) | Google Research | Advanced | Free | The foundational paper behind Zipkin, Jaeger and OpenTelemetry tracing |
| M18-003 | [Dynamo: Amazon's Highly Available Key-value Store (SOSP 2007)](https://www.allthingsdistributed.com/files/amazon-dynamo-sosp2007.pdf) | Amazon (DeCandia et al.), via All Things Distributed | Advanced | Free | One of the most influential industry papers; its ideas live on in Cassandra, Riak and DynamoDB |
| M18-004 | [The Raft Consensus Algorithm (paper, visualisation and resources)](https://raft.github.io/) | Diego Ongaro & John Ousterhout (Stanford) | Advanced | Free | Understandable consensus algorithm behind etcd (Kubernetes' datastore), Consul and many databases |
| M20-002 | [DORA research programme and annual reports](https://dora.dev/research/) | DORA (Google Cloud) | Intermediate-Advanced | Free (registration required) | The longest-running research programme on software delivery performance; reports are free |

## Standards & frameworks (also theoretical reading)

| ID | Resource | Publisher | Cost |
|---|---|---|---|
| M01-007 | [The Twelve-Factor App](https://12factor.net/) | Adam Wiggins (Heroku); community-maintained | Free |
| M05-007 | [Trunk Based Development](https://trunkbaseddevelopment.com/) | Paul Hammant & contributors | Free |
| M06-010 | [OWASP Top 10 CI/CD Security Risks](https://owasp.org/projects/top-10-cicd-security-risks) | OWASP Foundation | Free |
| M09-017 | [OpenGitOps principles](https://opengitops.dev/) | OpenGitOps (CNCF) | Free |
| M10-003 | [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) | Amazon Web Services | Free |
| M11-005 | [Azure Well-Architected Framework](https://learn.microsoft.com/en-us/azure/well-architected/) | Microsoft | Free |
| M11-006 | [Microsoft Cloud Adoption Framework for Azure](https://learn.microsoft.com/en-us/azure/cloud-adoption-framework/) | Microsoft | Free |
| M13-001 | [OWASP Top 10 (web application security risks)](https://top10.owasp.org/) | OWASP Foundation | Free |
| M13-002 | [OWASP API Security Top 10](https://api-security.owasp.org/) | OWASP Foundation | Free |
| M13-004 | [NIST Secure Software Development Framework (SSDF, SP 800-218)](https://csrc.nist.gov/projects/ssdf) | NIST | Free |
| M13-006 | [CIS Benchmarks](https://www.cisecurity.org/cis-benchmarks) | Center for Internet Security | Free (registration required) |
| M13-007 | [SLSA: Supply-chain Levels for Software Artifacts](https://slsa.dev/) | OpenSSF (Linux Foundation) | Free |
| M13-009 | [CycloneDX SBOM standard](https://cyclonedx.org/) | OWASP Foundation / Ecma International (ECMA-424) | Free |
| M15-009 | [Principles of Chaos Engineering](https://principlesofchaos.org/) | Chaos engineering community (originated at Netflix) | Free |
| M16-002 | [CNCF Platform Engineering Maturity Model](https://tag-app-delivery.cncf.io/whitepapers/platform-eng-maturity-model/) | CNCF TAG App Delivery | Free |
| M19-001 | [FinOps Framework (FinOps Foundation)](https://www.finops.org/framework/) | FinOps Foundation (Linux Foundation) | Free |
| M20-001 | [DORA capabilities catalog and metrics](https://dora.dev/capabilities/) | DORA (Google Cloud) | Free |
| M20-003 | [AWS Operational Readiness Reviews (ORR)](https://docs.aws.amazon.com/wellarchitected/latest/operational-readiness-reviews/wa-operational-readiness-reviews.html) | Amazon Web Services | Free |
