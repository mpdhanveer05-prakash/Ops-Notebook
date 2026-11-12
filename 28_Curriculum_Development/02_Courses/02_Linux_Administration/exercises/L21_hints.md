# C02-L21 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: collecting evidence quickly</summary>

Run `bash check.sh > ~/lab21/check-$(hostname).txt` on each VM first: each PASS line tells you which item is met, and the check script's source shows a command you can use as evidence. Then run the evidence commands yourself so your report shows real output, not the checker's summary.
</details>

<details><summary>Hint 2: outside-in tests</summary>

From ubu1 against rocky1 (and the other way round): `timeout 3 bash -c '</dev/tcp/rocky1/22' && echo open || echo closed`, the same for 3000 and 2121, and `curl -s -m 3 http://rocky1:3000/healthz`. From the host, use the host-only addresses. A test run on the server itself through `localhost` proves nothing about the firewall.
</details>

<details><summary>Hint 3: finding the Lynis changes that mattered</summary>

Compare the two report files: `diff <(grep -E '^(warning|suggestion)\[\]' ~/lab21/lynis-before.dat | sort) <(grep -E '^(warning|suggestion)\[\]' ~/lab21/lynis-after.dat | sort)`. Lines that disappeared are findings your baseline fixed. Pick the three that relate to the biggest threats (firewall, SSH, patching or MAC usually beat cosmetic ones), and look each up with `sudo lynis show details TEST-ID`.
</details>

<details><summary>Hint 4: choosing exceptions</summary>

Good candidates on lab VMs are suggestions that need extra infrastructure or would hinder learning: a separate partition for `/tmp` or `/var`, a GRUB password, a legal login banner, process accounting, a central syslog server. Write the threat the suggestion addresses, why the risk is acceptable *on a host-only lab VM*, and when you would revisit it (for example "before P01's servers are exposed beyond the host-only network").
</details>
