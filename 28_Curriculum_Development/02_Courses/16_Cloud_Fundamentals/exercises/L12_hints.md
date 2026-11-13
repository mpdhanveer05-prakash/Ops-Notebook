# C16-L12 First real deployment: Brewbase web on a cloud VM: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: shape of deploy.md</summary>

Number every step. Under each step write the command, then "Expected:" and one line of what you should see, then "If not:" and one line pointing to the C16-L11 or C16-L07 method. Put all placeholders in capitals at the top (REGION, KEY_NAME, DOMAIN, MYIP) so nothing is hidden inside a command.
</details>

<details>
<summary>Hint 2: finding resources by tag</summary>

On AWS use `--filters Name=tag:lab,Values=TAG` with the `describe-*` commands and `--query` to print only IDs. On Azure put everything in one resource group so one `az group delete` removes it, then verify with `az group exists`. On Google Cloud use `--filter="labels.lab=TAG"` for instances and disks, and remember that firewall rules use names or target tags rather than labels.
</details>

<details>
<summary>Hint 3: the dry-run pattern in Bash</summary>

Write a tiny function `run() { echo "+ $*"; [ "$DRY_RUN" = 1 ] && return 0; "$@"; }` and call every mutating command through it. Read-only listing commands can run for real. In dry-run mode, say clearly that the verification did not run, so a green result is not mistaken for proof.
</details>

<details>
<summary>Hint 4: making the script fail when something remains</summary>

Capture the listing in a variable and test `[ -n "$out" ]`. Some CLIs print `None` for an empty result with `--output text`; treat it as empty. Keep a `fail` variable and `exit $fail` at the end so that every check runs before you report.
</details>

<details>
<summary>Hint 5: the cost note</summary>

Make a table: item, unit price, quantity, monthly cost, source URL, date. Use 730 hours for a month. Add a line for the public IPv4 address even if the VM is within a free allowance, and say what the allowance covers. Do not copy prices from this course; look them up today.
</details>
