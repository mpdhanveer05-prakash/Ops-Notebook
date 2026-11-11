# C01-L06 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: start with the host</summary>

Tom's complaint is about the VM, but two of his evidence lines are about Windows. What does 98% memory together with 100% disk activity on the host mean? (Section 4.4.)
</details>

<details><summary>Hint 2: do the RAM arithmetic</summary>

8 GB = 8,192 MB. Subtract the VM's RAM. Compare what is left with the 4 GB a Windows 11 host needs. Then ask: does the guest's own `free -h` show a starved guest, or a comfortable one? Which side is suffering?
</details>

<details><summary>Hint 3: the vCPUs</summary>

Compare 6 vCPUs with the host's 8 logical processors and with the course rule of "at most half". What else on the host needs those processors while the VM is busy?
</details>

<details><summary>Hint 4: where did 71 GB come from?</summary>

The guest uses 31 GB. The VM folder is 71 GB. What else lives in the VM folder (section 5)? How old are those files, and what has been written since? Relate this to the host's 9 GB free.
</details>

<details><summary>Hint 5: the network line</summary>

`wget` exit status 4 means a network failure. It could be a separate fault, or a side effect of a host that is barely responding. You cannot be sure yet: say what you would check first (after fixing the host) and what you would check next if it still fails.
</details>

<details><summary>Hint 6: the order of fixes</summary>

Some fixes need the VM powered off; deleting snapshots merges data and may itself need some free space on the host. Which fix gives the host breathing room first? When do you re-test the network?
</details>

<details><summary>Hint 7: explaining snapshots to Tom</summary>

Use the picture from section 5: everything is in one folder on one disk, and snapshots are differences from a base file. What would happen to all three snapshots if the laptop's SSD died?
</details>
