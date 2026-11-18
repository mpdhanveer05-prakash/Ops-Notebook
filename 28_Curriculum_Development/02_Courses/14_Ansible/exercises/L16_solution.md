# L16 Knowledge Check — Solution

**Q1:** Ansible = push model, agentless (control node SSHes outward; no agent). Puppet = pull model, agent-based (Puppet agent on every node polls Puppet Server every 30 min for its compiled catalog).

**Q2:** Perforce acquired Puppet in 2022. Community fork = OpenVox (Apache 2.0).

**Q3:** Ruby (cookbooks contain recipes written in Ruby DSL with resource blocks).

**Q4:** AWS OpsWorks (Chef Automate) reached end of life May 2024. Customers migrated to Chef Infra under Progress Software or switched to Ansible/Puppet.

**Q5:** ZeroMQ — a high-performance asynchronous messaging library used as Salt's event bus between master and minions. Salt SSH provides agentless fallback.

**Q6:** A catalog is the per-node compiled list of resources the Puppet agent enforces. The Puppet Server compiles it from manifests + Hiera data each time the agent checks in.

**Q7:** Pillar — secure, master-side variable data delivered to specific minions. Equivalent to Ansible's `group_vars` / `host_vars`.

**Q8:** Salt beats Ansible when: (1) a new VM must be configured within seconds of provisioning (beacon detects the event, reactor triggers a state apply); (2) a service crash must be remediated automatically without waiting for a scheduled playbook run; (3) thousands of nodes must be orchestrated in parallel via the persistent ZeroMQ bus with sub-second latency.
