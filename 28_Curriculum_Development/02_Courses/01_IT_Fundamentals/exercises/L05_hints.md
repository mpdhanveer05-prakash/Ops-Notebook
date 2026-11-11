# C01-L05 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: which hypervisor and which ISO?</summary>

Two questions decide it: which operating system *edition* (Home or Pro?) and which CPU *architecture* (x86-64 or ARM64)? Ravi's "Ryzen" is an AMD x86-64 CPU; Mei's M3 is Apple Silicon. Section 4.1 has the table, section 4.4 the two download folders.
</details>

<details><summary>Hint 2: a firmware step for Ravi</summary>

"Virtualization: Disabled" in Task Manager means a firmware change before anything else. On AMD systems the setting is usually called **SVM Mode**. Write the route into the firmware from Windows 11 (Settings → System → Recovery → Advanced startup) so Ravi does not need to guess a key.
</details>

<details><summary>Hint 3: RAM arithmetic</summary>

Work in MB: 8 GB = 8,192 MB and 16 GB = 16,384 MB. Subtract the VM's RAM and check that at least 4,096 MB is left for the host.
</details>

<details><summary>Hint 4: vCPU arithmetic</summary>

Find the number of *logical* processors (threads), halve it, and compare with the course size of 2 (or 4 on hosts with 12 or more logical processors). Note that Ravi's CPU has 12 logical processors but only 8 GB of RAM: is it CPU or RAM that limits his VM?
</details>

<details><summary>Hint 5: disk arithmetic</summary>

Worst case = free space now − maximum virtual disk size − ISO size (about 6 GB, unless they delete it after installing). The result must be at least 10 GB.
</details>

<details><summary>Hint 6: expected values inside the guest</summary>

`nproc` equals the vCPU count. `free -h` total is a little under the RAM setting (roughly 2.7-2.9Gi for 3,072 MB, 3.7-3.9Gi for 4,096 MB). On UTM the disk device is `/dev/vda...`, and `hostnamectl` reports `arm64`.
</details>
