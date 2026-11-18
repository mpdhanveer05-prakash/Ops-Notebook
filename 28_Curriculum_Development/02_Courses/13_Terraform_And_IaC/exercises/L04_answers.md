# C13-L04 Variables, outputs, locals and expressions: knowledge check answers

1. **d.** `-var-file` on the command line has the highest precedence of the listed sources. Order, lowest to highest: default (`dev`), `TF_VAR_` (`test`), `terraform.tfvars` (`stage`), command line (`prod`).

2. **b.** A map of objects with `image` required and `port` optional. A list of strings, a set of anything and a tuple do not describe named records keyed by service name.

3. `"10.0.5.0/24"`. The /16 prefix plus 8 new bits makes a /24; network number 5 sets the third octet to 5. A /24 holds 2^8 = 256 addresses (254 usable hosts in classic IPv4 terms; cloud providers reserve a few more).

4. Any two of: it is stored in clear text in the state file (anyone who can read state can read it); `terraform output -raw` and `-json` print sensitive outputs in full; it may be written into a rendered file, a container environment (visible through `docker inspect`) or a log by something else; it is in the tfvars or shell history if passed on the command line. `sensitive` only hides the value in plan/apply/output display.

5. (1) The variable sources by precedence: `TF_VAR_*` environment variables in the shell, a `terraform.tfvars` or `*.auto.tfvars` in the directory; (2) the `-var` / `-var-file` options in the command or script that ran the plan (later ones win); (3) the template and locals: a `for` expression or default in the module could compute 9000 regardless. `terraform console` with the same options shows `var.services` and the local values.

6. `{ for name, s in var.services : name => s.port if s.port != null }`. The result for the example is `{ web = 8084 }`.

7. `sensitive = true` hides a value in output but the value is still stored in state and plan files. `ephemeral = true` means the value is not persisted to state or plan files at all and exists only during the run. Support depends on the tool version (the feature was added in Terraform and implemented separately in OpenTofu) and on the provider: a resource can only receive a write-only value if its provider exposes a write-only argument for it.

8. At variable validation, before any plan is computed. The reviewer (or CI log) sees `Error: Invalid value for variable`, the variable and value, and the team's `error_message`, with no resources planned or changed.

9. (a) `terraform output`; (b) `terraform output -raw <name>` (for a string); (c) `terraform output -json`. In a CI log, `-json` prints sensitive outputs in clear text, so a secret ends up in a log that many people can read.

10. `for_each` decides how many instances exist, and the graph is built from that. The tool evaluates expressions during planning; a key derived from an attribute that exists only after apply is unknown, so the number of instances would be unknown too. The tool therefore requires keys to be known at plan time.
