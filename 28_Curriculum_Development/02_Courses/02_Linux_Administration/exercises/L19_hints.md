# C02-L19 Practical assignment: hints

<details><summary>Hint 1: the policy</summary>

Answer five questions in plain sentences: who (groups), how (keys, passphrases), how access is granted and removed, how host keys are verified, how sshd changes are made. Every sentence should map to a setting or a procedure you can show.
</details>

<details><summary>Hint 2: ravi's key</summary>

Generate a separate key pair (as if on ravi's laptop) with a comment that names him, for example `-C ravi@laptop`. The comment makes revocation easy later.
</details>

<details><summary>Hint 3: the Match block</summary>

`Match` blocks go at the **end** of the configuration, because everything after a `Match` line belongs to it. In a drop-in: `AllowTcpForwarding no` first, then `Match Group ops` and an indented `AllowTcpForwarding yes`. Test with `sshd -T -C user=tom,host=x,addr=1.2.3.4` and `user=asha,...`.
</details>

<details><summary>Hint 4: revocation</summary>

Delete only the line with ravi's key comment from `~ravi/.ssh/authorized_keys` (`sed -i '/ravi@laptop$/d'`), then show his login fails and asha's still works. Removing him from `ops` would also work; say which you chose and why.
</details>
