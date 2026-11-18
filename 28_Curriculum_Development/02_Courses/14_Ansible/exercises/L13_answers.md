# L13 Knowledge Check — Answers

1. **What problem do execution environments solve?**
   They solve dependency drift — the problem where different control nodes or CI runners have different ansible-core versions, collection versions, or Python libraries, causing playbooks to behave differently. An EE bundles all dependencies into a single container image with pinned versions.

2. **What tool builds an execution environment image?**
   `ansible-builder` — it reads `execution-environment.yml` and builds a container image using Podman or Docker.

3. **What file defines the contents of an execution environment?**
   `execution-environment.yml` — specifies the base image, ansible-core version, collections (from Galaxy), Python packages (pip), and system packages.

4. **What does `ansible-navigator replay` do?**
   It replays a saved playbook run artifact (a JSON file recorded during a previous run), allowing you to inspect every task's arguments, result, and diff without connecting to any hosts. Useful for post-incident investigation.

5. **What is the status of AWX as of late 2024?**
   AWX releases were paused since version 24.6.1 (released 2024-07-02). The community should evaluate Semaphore as an open-source alternative.

6. **What does an automation controller add over running ansible-playbook from the CLI?**
   RBAC (role-based access control — who can run which jobs), credentials storage, job scheduling (cron-like), audit logs, project sync from Git, inventory management, and workflow templates that chain multiple playbooks.

7. **How does ansible-navigator differ from ansible-playbook?**
   ansible-navigator runs playbooks inside an execution environment container (by default), provides an interactive TUI for exploring tasks and output, records playbook artefacts for replay, and reads configuration from `ansible-navigator.yml`. ansible-playbook runs directly on the control node.

8. **What is Event-Driven Ansible and what does a rulebook define?**
   Event-Driven Ansible (EDA) reacts to events from external sources (webhooks, Kafka topics, Prometheus alerts). A rulebook defines: sources (where events come from), rules (conditions on events), and actions (what to do — run a playbook, set a fact, send a notification).
