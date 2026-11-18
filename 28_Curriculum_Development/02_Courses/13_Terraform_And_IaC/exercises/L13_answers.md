# C13-L13 Building machine images with Packer: knowledge check answers

1. **c.** Image baking installs and configures software into the image at build time, so boot is fast and consistent. Boot-time configuration (cloud-init, Ansible at start) installs software every time an instance starts, which is slower, depends on external services at runtime, and can produce different results on each boot if packages or scripts change. The trade-off: baked images are larger and require a rebuild to update software; boot-time config is more flexible for per-instance customisation.

2. A Packer template has three main top-level blocks: `packer` (required plugins), `source` (what to build from and where, for example a Docker builder or EC2 instance), and `build` (what to do — provisioners such as `shell`, `file`, `ansible`, and post-processors such as `docker-tag` and `manifest`). Variables and locals can also be used at the top level for parameterisation.

3. The `manifest` post-processor writes a JSON file (`manifest.json` by default) containing the artifact ID (the Docker image ID or AMI ID), build time, and builder name. Terraform consumes it via a `local_file` data source or by reading it in a `locals` block with `jsondecode(file("manifest.json"))`. The image ID is then passed to the `image` argument of the container or VM resource.

4. **b.** The Docker builder (`docker`) creates a container from a base image, runs provisioners inside it, and commits the result as a new Docker image. It requires a local Docker daemon. The `amazon-ebs` builder creates an EC2 instance and produces an AMI; the `qemu` builder produces a raw disk image; `googlecompute` builds a Google Cloud image. The Docker builder is the standard choice for local labs because it needs no cloud account.

5. `packer build -var-file=1.0.0.pkrvars.hcl .` reads variables from the named `.pkrvars.hcl` file and builds all sources in the current directory. Use `-only=docker.brewbase-worker` to build a specific source. The `-var` flag overrides a single variable inline. `packer validate` checks the template without building; `packer fmt` formats HCL2 files in place.

6. The `ansible` provisioner runs an Ansible playbook against the temporary instance. Packer handles the inventory automatically. The main advantage over a shell provisioner is that the playbook is reusable: the same role can run against an existing VM (via C14 / Ansible) and against a Packer build, keeping configuration consistent. The disadvantage is that Ansible must be installed on the machine running Packer.

7. Image retirement prevents VM instances from running software with known CVEs. A retiring pipeline: tag the image as deprecated in the registry or in HCP Packer, update the Terraform variable or data source to stop selecting it, drain and replace running instances over a maintenance window, and delete the deprecated image after all instances are replaced. HCP Packer tracks image lineage and can mark images as revoked.

8. **a.** The `file` provisioner runs before the `shell` provisioner in this template because Packer runs provisioners in the order they are declared. If `shell` ran first and depended on the uploaded application files, it would fail. Reading the `build.provisioners` list in order is the fastest way to diagnose a provisioner sequencing issue.
