# C12-L02 Building a container by hand with namespaces, cgroups and overlayfs: knowledge check answers

1. **c) uts.** The UTS namespace isolates the hostname and domain name. `pid` isolates process IDs, `mnt` the mount table and `net` network interfaces and ports.

2. **c) oom_kill.** `oom_kill` counts processes killed by the OOM killer in that cgroup. `max` counts how often the limit was hit (reclaim was attempted), `high` and `low` count events around the soft thresholds. A kill is usually accompanied by `oom` and `oom_kill` both increasing.

3. The PID namespace applies to children of the calling process, not to the process that called `unshare`. Without `--fork`, `unshare` runs the shell itself in the old namespace and the shell is not PID 1. With `--fork`, the child (the shell) is the first process of the new namespace. `ps` reads the `/proc` filesystem, and the mounted `/proc` belongs to the old PID namespace, so it keeps listing host processes until a new `/proc` is mounted inside the new mount namespace (`--mount-proc` does both).

4. The image layers are the read-only `lowerdir`; the container's changes go to the writable `upperdir`; `merged` shows the combination. Writing to a file that exists only in the lower layer first copies the *whole file* to the upper layer (copy-up) and then modifies the copy, so the lower layer stays unchanged (copy-on-write). Deleting a lower file creates a whiteout in the upper layer (a character device 0/0 with the same name) that hides it. Writing one byte to a large lower file copies all of it first, which costs time and disk space.

5. 256 MiB = 256 x 1,048,576 = **268435456** bytes for `memory.max`. A quarter of a CPU with a 100 ms (100,000 microsecond) period is a quota of 25,000 microseconds, so `cpu.max` is **`25000 100000`**.

6. `OOMKilled: false` says Docker did not record an OOM kill for this container, so look elsewhere. Steps: check `docker inspect` for the exit code and `Finished` time; run `docker events` or read the host log with `journalctl -k | grep -i -E 'oom|killed process'` to see whether the kernel killed it anyway (for example the host ran out of memory outside the container's cgroup limit); look at `memory.events` for the container's cgroup; check whether something sent SIGKILL deliberately (`docker kill`, an orchestrator, a script, a stop that exceeded its grace period, so SIGKILL followed an ignored SIGTERM). The key facts used: 137 = 128 + 9 = SIGKILL, and SIGKILL has several possible senders.

7. Uploaded files are written to the container's upper layer, which is deleted with the container, so they are lost at redeploy. Writes to large files that exist in a lower layer force copy-up of the whole file, and the overlay adds overhead, which makes some writes slow. Fix: store uploads on a named volume or bind mount (C12-L12), or in object storage; keep the container filesystem for code and read-only content.

8. Example (names as given):
   ```bash
   sudo ip netns add ns1
   sudo ip link add br1 type bridge
   sudo ip addr add 10.50.0.1/24 dev br1
   sudo ip link set br1 up
   sudo ip link add vh1 type veth peer name vc1
   sudo ip link set vh1 master br1 && sudo ip link set vh1 up
   sudo ip link set vc1 netns ns1
   sudo ip netns exec ns1 ip addr add 10.50.0.2/24 dev vc1
   sudo ip netns exec ns1 ip link set vc1 up
   sudo ip netns exec ns1 ip link set lo up
   ping -c 1 10.50.0.2 && sudo ip netns exec ns1 ping -c 1 10.50.0.1
   ```
   Credit any correct equivalent; the two pings (host to namespace and back) are the proof.

9. Namespaces (what it sees; for example pid or net), cgroups (what it may use; for example `memory.max`), and a root filesystem from overlayfs with a mount namespace (which files it sees). A hand-made container lacks: image pulling and layer management, dropped capabilities and a default seccomp profile, a user-namespace mapping, managed networking with NAT and port publishing, logging and restart handling, and an API. Credit mentioning any two.
