# L15 Knowledge Check — Solution

**Q1:** Terraform = provision infrastructure (VMs, networks, DNS). Ansible = configure running systems (software, files, services). Clean boundary: Ansible starts after Terraform outputs show the hosts.

**Q2:** `wait_for_connection` polls until SSH responds or `timeout` seconds elapse. If timeout: task fails with `UNREACHABLE`.

**Q3:** `cloud.terraform.terraform_provider` — reads `terraform.tfstate` from `project_path`.

**Q4:** (1) Terraform marks the resource created even if Ansible fails. (2) `terraform destroy` doesn't clean up Ansible configuration. Use a pipeline step instead.

**Q5:** The Ansible provisioner runs the playbook inside the Packer build environment, installing software into the image before it's snapshotted.

**Q6:** Use `terraform output -json > outputs.json` then write a script or use `jinja2` to generate `inventory.yml` from the JSON, or use the `cloud.terraform` inventory plugin.

**Q7:** `UNREACHABLE: Failed to connect to the host`. Use `ansible.builtin.wait_for_connection` as the first task with `gather_facts: false`.

**Q8:** Baked image boots faster (software pre-installed). Boot-time configured is easier to update (change playbook, re-run; no image rebuild needed).
