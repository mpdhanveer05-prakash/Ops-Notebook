# C13-L06 Understanding and managing state: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the report</summary>

`jq '.version, .serial, .lineage' terraform.tfstate` gives the first three items; `terraform state list` gives the addresses. For secrets, search for obvious names: `jq -r '.. | strings | select(test("PASSWORD"))' terraform.tfstate`.
</details>

<details>
<summary>Hint 2: proving nothing was recreated</summary>

Run `docker inspect -f '{{.Id}}' c13-lab06-db` before the rename and after. If the ID is the same, the container was never replaced.
</details>

<details>
<summary>Hint 3: the moved block approach</summary>

In a fresh copy of the stack, rename the resource in code and add `moved { from = docker_container.db  to = docker_container.database }` in the same configuration. `terraform plan` should show the move and no destroy or create.
</details>

<details>
<summary>Hint 4: refresh-only</summary>

`docker stop c13-lab06-db`, then `terraform plan -refresh-only`. Read the note "Objects have changed outside of Terraform" and the sentence saying no actions will be taken.
</details>

<details>
<summary>Hint 5: the threat statement</summary>

Protects against: leaked or over-shared backend storage, accidental commits of the file, curious readers of backups. Does not protect against: anyone who runs the tool with the key, a compromised CI that holds the key, loss of the key. The key belongs in a managed secret store or key service with its own backup, never in the repository.
</details>
