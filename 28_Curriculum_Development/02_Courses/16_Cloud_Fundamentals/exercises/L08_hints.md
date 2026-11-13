# C16-L08 Virtual networks, subnets and routing from first principles: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: choosing the block</summary>

Existing blocks use 10.10, 10.20 and 10.30 as the second octet. The acquired company uses 10.40.0.0/16. The office is 192.168.0.0/16 and the pretend office range 10.0.0.0/16 is excluded. Pick the next free /16 after those, and write down why it overlaps nothing.
</details>

<details>
<summary>Hint 2: copy the offsets</summary>

Copy the `prod` rows of the sample CSV, change the environment name and change only the second octet of the addresses. Keep the same public, app and data offsets so that a person can read the plan.
</details>

<details>
<summary>Hint 3: passing the extra ranges to the checker</summary>

`python3 cidrcheck.py plan.csv --onprem 192.168.0.0/16 10.0.0.0/16 10.40.0.0/16`. The `--onprem` list replaces the default, so repeat the two defaults if you still want them.
</details>

<details>
<summary>Hint 4: the three route tables</summary>

Every table starts with the local route for the whole /16. Add only what the tier needs: public gets a default to the internet gateway; app gets a default to NAT; data gets nothing else.
</details>

<details>
<summary>Hint 5: the three destinations</summary>

For each destination, list every row that contains it, then pick the longest prefix. Think about 192.168.4.4: which row matches, and what does that mean for reaching the office?
</details>

<details>
<summary>Hint 6: the package-download story</summary>

Walk the packet from the instance: its default gateway (the subnet router), the app route table, the NAT gateway in a public subnet (source rewrite and stored mapping), the public route table, the internet gateway, the mirror; then the reply back through the mapping.
</details>
