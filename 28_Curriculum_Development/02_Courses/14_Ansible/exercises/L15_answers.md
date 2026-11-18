# L15 Knowledge Check — Answers

1. **What is the division of responsibility between Terraform/OpenTofu and Ansible?**
   Terraform/OpenTofu provisions infrastructure — creates VMs, networks, DNS records, load balancers, storage. Ansible configures what's already running — installs and configures software, manages files and services, deploys application code.

2. **What does `wait_for_connection` do?**
   It polls the managed host (via SSH or WinRM) until a connection is established or the timeout expires. Used after provisioning to pause the playbook until the new host's SSH daemon is ready to accept connections.

3. **What inventory plugin reads Terraform state directly?**
   `cloud.terraform.terraform_provider` — it reads `terraform.tfstate` from the specified `project_path` and creates Ansible hosts from Terraform resources.

4. **Why should you avoid Terraform's `local-exec` provisioner for running Ansible?**
   Terraform doesn't handle Ansible failures correctly (the resource is marked created even if Ansible fails). `terraform destroy` doesn't re-run Ansible to clean up. The state becomes inconsistent because Terraform has no way to track Ansible's configuration state. Use a separate pipeline step instead.

5. **What is the Packer + Ansible pattern and when would you use it?**
   Use Packer to build a machine image with software pre-installed (the Ansible playbook runs during the Packer build, not at boot time). Use this for base software that changes rarely (monitoring agents, security hardening, runtimes). The result is a faster boot time since software is already installed.

6. **What handoff pattern uses `terraform output -json` to generate inventory?**
   The output-to-inventory pattern: after `terraform apply`, run `terraform output -json` to get the IP addresses and resource info, then use a script or jinja2 template to generate an Ansible inventory file.

7. **What happens if you run ansible-playbook before `wait_for_connection` succeeds?**
   The playbook fails with `UNREACHABLE` because SSH is not yet ready on the newly provisioned host. The standard pattern is to put `wait_for_connection` as the first task in a `gather_facts: false` play.

8. **What is the difference between a baked image and a boot-time configured server?**
   A baked image has software pre-installed; new servers launch from it and are ready faster. A boot-time configured server starts from a minimal image and runs Ansible (or cloud-init) on first boot. Baked images are faster but require image rebuilds for software updates; boot-time configuration is more flexible but slower.
