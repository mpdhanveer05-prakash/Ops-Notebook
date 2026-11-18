# L15 Knowledge Check — Hints

1. Terraform creates resources in the cloud. Ansible configures software on those resources. Neither tool should do the other's job. Where exactly does one tool's responsibility end and the other's begin?

2. When Terraform creates a VM, the VM takes time to boot and start SSH. `wait_for_connection` is a module that waits. What does it wait for, and what happens if it times out?

3. Terraform writes state to `terraform.tfstate`. There is an Ansible inventory plugin that reads this file. What is its name? (Hint: it's in the `cloud.terraform` collection.)

4. `local-exec` runs a command on the machine running Terraform. What are the two main problems with using it to run `ansible-playbook`?

5. Packer builds images. The Packer HCL file has a `provisioner "ansible"` block. What does this provisioner do during the image build?

6. `terraform output -json` returns resource information as JSON. How do you turn this into an Ansible inventory?

7. You run `ansible-playbook` right after `tofu apply`. SSH is not ready yet. What error do you see and what module prevents it?

8. You have two servers: one baked from an image with NGINX pre-installed, one that installs NGINX on first boot. Which boots faster? Which is easier to update software on?
