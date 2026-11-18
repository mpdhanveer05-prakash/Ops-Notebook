---
id: C14-L16
title: "Configuration management tools compared"
course: C14
module: C14-M5
lesson_number: 16
status: draft
validated_on: null
level: intermediate
type: concept
estimated_minutes: 75
---

# Configuration management tools compared

## 1. Lesson introduction

Ansible is not the only configuration management tool, and it is not always the right choice. Teams inherit Puppet estates. Enterprises run Chef cookbooks written over a decade. Salt powers event-driven automation at network scale. Understanding where each tool came from, how it works, and what its current state is — including who owns it now — equips you to make informed recommendations, contribute to migration projects, and read job descriptions accurately.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Explain Ansible's architecture (control node, push model, SSH) | C14-L01 |
| Understand basic configuration management concepts (idempotence, convergence) | C14-L01 |

## 3. Learning objectives

After this lesson you will be able to:

- Compare Ansible, Puppet, Chef, and Salt on model (push or pull, agent or agentless), language, state handling, and ecosystem
- Explain the current status of each tool (OpenVox fork, Chef under Progress, Salt under Broadcom, AWX pause)
- Recommend a tool, or a migration path, for a given estate and team

## 4. Conceptual explanation

### Comparison table

| | Ansible | Puppet | Chef Infra | Salt |
|---|---|---|---|---|
| Model | Push, agentless | Pull, agent | Pull, agent + server | Push and pull, agent |
| Language | YAML | Puppet DSL (Ruby-based) | Ruby (cookbooks/recipes) | YAML + Python (SLS) |
| Transport | SSH / WinRM | HTTPS to Puppet server | HTTPS to Chef Infra Server | ZeroMQ (event bus) or SSH |
| State | Desired-state modules | Catalog + resources | Resource providers | States + grains |
| Testing | Molecule + ansible-lint | rspec-puppet + PDK | Test Kitchen + InSpec | Kitchen-salt + testinfra |
| Controller | AWX / AAP (paused/subscription) | Puppet Enterprise | Chef Automate | None bundled (Saltify?) |
| Learning curve | Low (YAML) | Medium (DSL) | High (Ruby) | Medium |

### Puppet — current status

**Puppet** was the dominant configuration management tool from 2005-2015. It uses a declarative DSL to describe desired state, compiles a catalog on a central server, and agents apply the catalog every 30 minutes.

**Perforce** acquired Puppet in 2022. The community fork is **OpenVox** (openVox.dev), which continues active development under the Apache 2.0 license. Enterprises still running Puppet Enterprise should evaluate OpenVox as the migration path.

**Key concepts:** manifests, modules, classes, facts (Facter), Hiera (data layer), Forge (module hub), node classifier.

### Chef Infra — current status

**Chef Infra** (formerly just "Chef") was created by Adam Jacob in 2009 and uses Ruby DSL for recipes and cookbooks. The Chef Server stores the node list; agents (Chef Client) poll it periodically.

**Progress Software** acquired Chef in 2020. **AWS OpsWorks (Chef Automate)** reached end of life in May 2024. Active installations should migrate to Chef Infra with the Progress support model, or to Ansible/Puppet if the Ruby expertise is not available.

### Salt (SaltStack) — current status

**Salt** (SaltStack) uses a master/minion architecture with a **ZeroMQ event bus** for fast, real-time communication. Its event-driven model makes it faster than Puppet/Chef at large scale. States are written in YAML with Jinja2 (`.sls` files — recognisable to Ansible users).

**Broadcom** acquired VMware (which had acquired SaltStack) in 2024, and moved the package repositories. The open-source edition remains available but the repository URLs changed, breaking existing installations. Community members should verify the current repository locations before upgrades.

**Key concepts:** master, minion, states, grains (facts), pillars (variable data), beacons (event sources), reactors (event handlers), Salt SSH (agentless mode).

### Key terms

| Term | Definition |
|---|---|
| Pull model | Agent on each node polls a central server for its configuration catalog |
| Push model | Central controller SSHes or uses ZeroMQ to push changes to nodes |
| Catalog | A compiled set of resources for a specific node (Puppet term) |
| Cookbook | A Chef bundle of recipes; equivalent to an Ansible role |
| State (Salt) | A Salt unit of configuration; similar to an Ansible task list |
| Grain | A Salt fact (system data collected by the minion) |
| Pillar | Salt's equivalent of Ansible group_vars — data for nodes |
| OpenVox | Community fork of Puppet under Apache 2.0 |

## 5. Architecture and working principles

```mermaid
%% C14-D11
graph TD
    subgraph Pull["Pull model (Puppet, Chef)"]
        PS[Puppet Server / Chef Server]
        A1[Agent node 1]
        A2[Agent node 2]
        PS -->|catalog / cookbook| A1
        PS -->|catalog / cookbook| A2
        A1 -->|facts / check-in| PS
        A2 -->|facts / check-in| PS
    end
    subgraph Push["Push model (Ansible)"]
        CN[Control Node]
        M1[Managed node 1]
        M2[Managed node 2]
        CN -->|SSH playbook| M1
        CN -->|SSH playbook| M2
    end
    subgraph Hybrid["Push+Pull model (Salt)"]
        SM[Salt Master]
        MIN1[Minion 1<br/>ZeroMQ]
        MIN2[Minion 2<br/>ZeroMQ]
        SM <-->|event bus| MIN1
        SM <-->|event bus| MIN2
    end
```

## 6. Real-world engineering examples

**Migration Puppet → Ansible:** A team at a mid-sized retailer maintained 800 lines of Puppet manifests for their web tier. When the Puppet Enterprise license came up for renewal, they evaluated Ansible. Migration took three sprints: map Puppet resources to Ansible modules, rewrite in YAML, test with Molecule, decommission the Puppet server. The monthly license cost went to zero.

**Keeping Chef:** A financial services firm had 300 cookbooks written over eight years by a team fluent in Ruby. The testing infrastructure (Test Kitchen, InSpec) was mature. They renewed with Progress Software and kept Chef Infra — the expertise and existing tests justified staying over the cost of a full rewrite.

**Salt for network events:** A telco used Salt's event bus and reactors to automatically update firewall rules when new VMs were provisioned. Ansible could not easily replicate the real-time event-driven behaviour; Salt's minion/reactor model was the right fit.

## 7. Technical demonstration

This is a concept lesson. The demonstration compares equivalent configurations across tools.

**Task: Ensure the `brewbase` user exists**

Ansible:
```yaml
- ansible.builtin.user:
    name: brewbase
    state: present
    shell: /bin/bash
```

Puppet (manifest):
```puppet
user { 'brewbase':
  ensure => present,
  shell  => '/bin/bash',
}
```

Chef (recipe):
```ruby
user 'brewbase' do
  shell '/bin/bash'
  action :create
end
```

Salt (state):
```yaml
brewbase_user:
  user.present:
    - name: brewbase
    - shell: /bin/bash
```

All four are idempotent. The syntactic differences are surface-level; the underlying model is the same.

**Migration readiness checklist:**

```text
Before migrating away from Puppet/Chef/Salt:
[ ] Inventory of all manifests/cookbooks/states
[ ] Map each resource type to the Ansible module equivalent
[ ] Identify gaps (resources with no Ansible equivalent → custom module or DSC)
[ ] Run both tools in parallel on a test host — compare results
[ ] Decommission old tool only after Ansible reaches full parity + idempotence test
```

## 8. Hands-on lab

This lesson has no lab. The practical assignment replaces it.

## 9. Common mistakes and troubleshooting

| Mistake | Impact | Reality |
|---|---|---|
| Assuming Ansible is always the right choice | Wrong tool for the job | Pull models auto-remediate drift; push models need scheduled runs |
| Migrating for migration's sake | High cost, little gain | Evaluate whether the current tool's problems are real or perceived |
| Underestimating Chef's Ruby learning curve | Slow adoption | Chef is powerful but requires Ruby knowledge; Ansible's YAML barrier is lower |
| Trusting Broadcom's Salt packaging without verifying | Broken installations | Check current repository locations before upgrading Salt |

## 10. Best practices

- Evaluate tools against your team's skills, not just feature lists
- For greenfield estates: Ansible is the simplest starting point
- For large pull-model estates (1000+ nodes with drift auto-correction): Puppet/Salt may outperform Ansible
- For event-driven automation: Salt's event bus or Ansible EDA rulebooks
- Document the tool choice and its rationale for the team that inherits the estate

## 11. Knowledge check

1. What is the main architectural difference between Ansible and Puppet?
2. What company owns Puppet? What is the community fork called?
3. What language are Chef cookbooks written in?
4. What happened to AWS OpsWorks in 2024?
5. What transport protocol does Salt use for real-time minion communication?
6. What is a Puppet catalog?
7. What is Salt's equivalent of Ansible's `group_vars`?
8. For which use case would you recommend Salt over Ansible?

## 12. Practical assignment

1. Write a one-page comparison of Ansible and Puppet for a team currently running Puppet Enterprise that is evaluating migration. Cover: cost, learning curve, operational model, migration risk.
2. Find the OpenVox website and identify the latest stable release. Would you recommend it for a new Puppet deployment?
3. Write the equivalent of this Ansible task in Puppet DSL and in a Salt state:
   ```yaml
   - ansible.builtin.service:
       name: nginx
       state: started
       enabled: true
   ```
4. Identify three scenarios where the pull model's auto-remediation gives a concrete advantage over Ansible's push model.

## 13. Lesson summary

Ansible, Puppet, Chef, and Salt all implement desired-state configuration management but differ significantly in model, language, and operational requirements. Ansible (push, agentless, YAML) dominates new deployments. Puppet (pull, agent, DSL) has an active community fork in OpenVox. Chef (pull, agent, Ruby) is under Progress Software with AWS OpsWorks reaching end of life in 2024. Salt (push+pull, event bus, YAML) is under Broadcom after the VMware acquisition with repository changes requiring verification. The right choice depends on the team's skills, the estate's scale, and whether event-driven auto-remediation is a requirement.

## 14. Further learning

- OpenVox documentation: openvox.dev
- Chef documentation: docs.chef.io
- SaltStack documentation: docs.saltproject.io (verify current repository URLs)
- C24-L21: Platform engineering — choosing CM tools for internal developer platforms
