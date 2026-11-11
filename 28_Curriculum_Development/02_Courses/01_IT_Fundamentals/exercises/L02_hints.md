# C01-L02 Practical assignment: hints

Open one hint at a time, and only after a real attempt at that part.

<details><summary>Hint 1: totals for the server</summary>

The R2-200 has two sockets. Multiply cores per socket and threads per socket by the number of sockets. For storage, count every drive group separately and note its type: SATA SSD, NVMe SSD or HDD.
</details>

<details><summary>Hint 2: server features</summary>

Go through the server column line by line and ask "what happens on the laptop if this part fails?" Power, memory errors, drives, network ports and remote access each give you one feature. Each feature needs a failure it addresses, not just its name.
</details>

<details><summary>Hint 3: the VM calculation</summary>

Work out the two limits separately. CPU: total threads minus the 4 reserved, then divide by 2 vCPUs per VM. RAM: 256 GiB minus the 16 GiB reserved, then divide by 4 GiB per VM. The smaller answer is how many VMs fit, and the resource that produced it is the limit.
</details>

<details><summary>Hint 4: which storage for what</summary>

Match each job to the property that matters most: the hypervisor needs reliability more than speed (look for the group that is already mirrored); a busy database needs many fast random reads; backups need lots of cheap capacity. Hot-swap matters wherever a failed drive must be replaced without stopping the server.
</details>

<details><summary>Hint 5: 1,000 random reads</summary>

Multiply 1,000 by the time per read, keeping units: 1,000 × 8 ms and 1,000 × 0.1 ms. Convert the answers to seconds. The ratio is the HDD time divided by the NVMe time. To explain it, think about what the HDD must physically do for every random read.
</details>

<details><summary>Hint 6: the note to the IT lead</summary>

Sentence 1: why the laptop suits a developer (fast CPU for its size, NVMe SSD, portable). Sentence 2: what it lacks for 24/7 shared use, in plain words ("a second power supply", "memory that corrects its own errors", "a way to restart it remotely when it freezes"). Sentence 3: a practical conclusion, such as memory size (16 GB soldered, so only about 3 VMs of 4 GiB after the laptop's own needs) or the recommendation to buy the server.
</details>
