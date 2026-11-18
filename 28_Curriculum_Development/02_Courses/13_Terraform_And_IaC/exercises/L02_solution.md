# C13-L02 First configuration with Terraform and OpenTofu: reference solution and marking notes

The reference configuration is `labs/LAB02_Run_Brewbase_Web_On_Docker_With_Both_Tools/files/solution_main.tf`. For the assignment, add:

```hcl
variable "web_image" {
  type    = string
  default = "nginx:1.27-alpine"
}

variable "page_title" {
  type    = string
  default = "Brewbase web"
}
```

and change `docker_image.web.name` to `var.web_image` and `local_file.index.content` to `"<h1>${var.page_title}</h1>\n"`. Authoring note: written without Terraform, OpenTofu or Docker available; not executed.

## Expected observations

- Changing `page_title` and planning shows `# local_file.index must be replaced`, a `-/+` marker, `# forces replacement` on `content`, and `Plan: 1 to add, 0 to change, 1 to destroy.` The container is not touched because none of its arguments changed.
- Lock files: the Terraform directory refers to `registry.terraform.io/kreuzwerker/docker` and the OpenTofu directory to `registry.opentofu.org/kreuzwerker/docker`.
- Three acceptable differences: binary name and banner text; registry address in the lock file; wording of some messages. (Valid answers depend on the versions used.)

## Marking notes

| Criterion | Evidence |
|---|---|
| Both tools run the workflow | `plan -detailed-exitcode` exits 0 after apply, in each directory |
| Versions pinned | `required_version`, `~>` constraints on both providers, no `latest` tag |
| Variables used | page text reflects `page_title`; image tag from `web_image` |
| Replacement read correctly | README names `-/+` and the exact summary line |
| Repository hygiene | lock files tracked; no `.terraform/` or state tracked |
| Cleanup | `docker ps -a` shows no Brewbase container |

Common errors: sharing one directory for both tools; forgetting `depends_on` so the bind mount is created by Docker as an empty root-owned directory and the page returns 403 or the nginx default; leaving `-auto-approve` in the README commands without a caveat.
