# C13-L17 Pulumi - infrastructure in a general-purpose language: knowledge check answers

1. The Pulumi equivalents: `terraform init` → `pulumi login` + `pulumi stack init`; `terraform plan` → `pulumi preview`; `terraform apply` → `pulumi up`; `terraform destroy` → `pulumi destroy`. Both tools maintain a state store; Pulumi uses a backend (local `~/.pulumi` by default or Pulumi Cloud) while Terraform uses a backend configured in HCL. Both track resources and produce a preview of changes before applying.

2. A Pulumi stack is an isolated deployment of a project — equivalent to a Terraform workspace or a directory-per-environment root. Each stack has its own state, its own config values and its own outputs. A project is the code (the `Pulumi.yaml` and program files); a stack is a named instance of the project applied to an environment. `pulumi stack select dev` switches to the dev stack.

3. In HCL, every resource argument is an expression in the domain-specific language. In Python (Pulumi), the same logic is a standard Python expression: `for` loops for `count`-like patterns, `dict` comprehensions for `for_each`-like patterns, `if/else` for conditionals, and standard library functions for string manipulation. The result is more familiar to developers but less self-documenting for infrastructure specialists. HCL's declarative style makes intent clearer; Python's flexibility makes abstraction easier.

4. Pulumi unit testing mocks resource creation and replaces provider calls with custom logic that returns controlled values, without touching real infrastructure. The test framework (`pulumi.runtime.mocks`) intercepts the resource registration and data source calls. Example:
   ```python
   pulumi.runtime.set_mocks(MyMocks())
   # MyMocks.call() intercepts data source lookups
   # MyMocks.new_resource() intercepts resource creation
   ```
   Tests assert on output values and resource properties without a live provider.

5. The CDK for Terraform (CDKTF) was archived (deprecated) in 2024. Existing users should migrate to native HCL, to Pulumi (which has a larger community), or to the AWS CDK if they are AWS-only. CDKTF offered a TypeScript/Python layer over Terraform HCL synthesis; its abandonment is a reminder to evaluate the maintenance status of abstraction layers before adopting them.

6. Pulumi component resources are reusable logical groups of physical resources, analogous to Terraform modules. A component is a class that extends `pulumi.ComponentResource`. It creates child resources in its constructor and can expose outputs as properties. Component resources appear as a single node in the Pulumi resource graph, making plans easier to read.

7. Bridged Terraform providers let Pulumi use Terraform providers directly via the `pulumi-terraform-bridge`. Any Terraform provider can be wrapped as a Pulumi package. This gives Pulumi access to the full Terraform provider ecosystem without requiring native Pulumi providers. The resulting packages behave like native Pulumi providers from the user's perspective but are slower to compile and may lag behind provider updates.

8. **b.** `pulumi login --local` configures Pulumi to use the local filesystem as the state backend, stored in `~/.pulumi`. This is equivalent to Terraform's `local` backend. It is suitable for local development and labs where a managed service is not needed. `pulumi login` without `--local` connects to Pulumi Cloud.
