# C12-L02 Make a container with nothing but the kernel: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: overlay will not mount</summary>

Overlayfs needs three directories and a mount point, all existing: `lower`, `upper`, `work` and `merged`. `work` must be empty and on the same filesystem as `upper`. Use absolute paths (`$PWD/lower`). If the error is `wrong fs type`, run `sudo modprobe overlay`.
</details>

<details>
<summary>Hint 2: the memory limit does not apply</summary>

A limit applies only to processes inside the cgroup. Check `cat /sys/fs/cgroup/c12lab02/cgroup.procs` while the container runs from another terminal. The trick in the lesson is to write the shell's own PID (`$$`) into `cgroup.procs` and then `exec` the next program, so every child inherits membership. Also confirm `memory.max` shows `67108864` and `memory.swap.max` shows `0`.
</details>

<details>
<summary>Hint 3: PID 1 and /proc</summary>

`unshare --fork --pid` makes the forked child PID 1. `ps` still lists the host unless the child mounts a new `/proc` after the mount namespace exists. `run_container.sh` does the `mount -t proc` after `unshare --mount`, and the mount namespace is private so the host never sees that mount.
</details>

<details>
<summary>Hint 4: the container cannot ping the bridge</summary>

Both ends of the veth must be up and have addresses in the same subnet. The end inside the namespace needs `ip link set vc-c12l2 up` and `ip addr add 192.168.77.2/24 dev vc-c12l2` run through `ip netns exec`. The host end must be attached to the bridge with `master br-c12l2` and brought up, and the bridge needs its own address and must be up.
</details>

<details>
<summary>Hint 5: finding the whiteout</summary>

Look in `upper/etc/`, not in `merged`. `ls -l` shows the whiteout as a character device: the mode starts with `c` and the size column reads `0, 0`. `test -c <path>` is the shell test for a character device.
</details>

<details>
<summary>Hint 6: the explanation</summary>

Make a three-row table: property (own PID 1, own hostname, own interfaces, 64 MiB limit, own files, copy-on-write), the feature (pid namespace, uts namespace, net namespace, cgroup memory controller, mount namespace with chroot and overlay, overlayfs upper layer) and the evidence from your run. For "does the limit apply to the hog only", read `cgroup.procs` (or reason from the command: everything started after the shell joined the cgroup is inside it, including the shell).
</details>
