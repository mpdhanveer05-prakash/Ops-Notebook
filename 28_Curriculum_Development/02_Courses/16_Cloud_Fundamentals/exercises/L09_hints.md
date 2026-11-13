# C16-L09 Cloud firewalls, stateful and stateless: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: getting the db namespace</summary>

`WITH_DB=1 sudo -E bash netlab.sh up` adds the namespace `c16-db` (10.10.3.10/24, router 10.10.3.1/24, default route via the router). The data subnet is masqueraded and blocked from the uplink by the LAB08 base rule; check with `sudo bash netlab.sh status`.
</details>

<details>
<summary>Hint 2: the db rule set</summary>

Copy the app rule set from `rules.sh` and change the table name, the allowed source (`10.10.2.10`) and the port (`5432`). Keep `policy drop`, the loopback accept and `ct state established,related accept`. Nothing else.
</details>

<details>
<summary>Hint 3: a stand-in database</summary>

You do not need PostgreSQL. Run `python3 -m http.server 5432 --bind 10.10.3.10` inside the db namespace and test with `curl`, or use `nc -l`. The firewall cares only about the port.
</details>

<details>
<summary>Hint 4: the two router rules</summary>

The request: in from `r-app`, out to `r-db`, source 10.10.2.10, destination 10.10.3.10, tcp dport 5432. The reply: in from `r-db`, out to `r-app`, source 10.10.3.10, destination 10.10.2.10, tcp sport 5432, tcp dport in the ephemeral range. `rules.sh` writes both when `WITH_DB=1`; write them by hand first.
</details>

<details>
<summary>Hint 5: the test script</summary>

Wrap each check in a function that returns the exit status of `curl -fsS --max-time 3 URL` inside the right namespace (`ip netns exec`). For checks that must be blocked, print PASS when the command fails. Exit non-zero if any line was FAIL.
</details>

<details>
<summary>Hint 6: demonstrating the missing reply rule</summary>

Remove only the reply rule: `nft -a list chain inet c16acl forward` shows rule handles; `nft delete rule inet c16acl forward handle N`. The app-to-db check should now hang for three seconds and print FAIL.
</details>
