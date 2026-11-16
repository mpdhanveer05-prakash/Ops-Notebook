# C12-L02 Make a container with nothing but the kernel: reference solution and marking notes

`labs/LAB02_Make_A_Container_With_Nothing_But_The_Kernel/solution.sh` performs the build. Its core is the sequence from lesson section 5.2: overlay mount, cgroup with limits, network namespace and bridge, then one command that joins the cgroup, enters the network namespace, unshares pid, mount, uts and ipc, mounts `/proc`, sets the hostname and chroots into the overlay.

## Expected evidence

| Check | Expected |
|---|---|
| `pid1` | `1` (the shell is the first process of the new PID namespace) |
| `hostname` | `brewbox`, different from the host |
| `ping_gateway` | `ok` (veth to bridge) |
| `hog_status` | `137` = 128 + 9, SIGKILL from the OOM killer |
| `memory.events` | `oom_kill` greater than 0; the exact counters of `max` and `oom` vary |
| `memory.max` | `67108864` (64 x 1024 x 1024) |
| `lower/etc/motd` | `lower layer` (never changed) |
| `upper/etc/motd` | `changed by the container` (copy-up) |
| `upper/etc/deleteme` | character device 0, 0 (whiteout); `lower/etc/deleteme` still exists |

## Marking the explanation (explain.md)

| Property | Correct feature | Common mistake |
|---|---|---|
| PID 1, private process list | pid namespace plus a fresh `/proc` | crediting `chroot` |
| hostname brewbox | uts namespace | crediting the pid namespace |
| only `lo` and the veth | net namespace | saying the bridge isolates it |
| 64 MiB | cgroup v2 `memory.max` (with `memory.swap.max=0` so swap cannot hide the limit) | saying "ulimit" |
| own `/` | mount namespace plus overlay root with `chroot` (real runtimes use `pivot_root`) | calling chroot a security boundary |
| copy-on-write | overlayfs upper layer | saying the lower layer is copied at start |

A good answer lists two things a real runtime adds from: dropped capabilities, seccomp, user namespaces, layer management and image pulling, NAT and port publishing, logging, restart handling, an API.

**Does the 64 MiB limit apply to the hog only?** No. The limit applies to the whole cgroup: the `ip netns exec` helper, `unshare`, the shell (PID 1 inside) and the hog all joined it, because the shell wrote its PID into `cgroup.procs` before `exec`. Memory used by any of them, plus page cache charged to the cgroup, counts toward the 64 MiB. The OOM killer chooses the process using the most memory, which here is the hog.

## Common deductions

- Running without `--fork` and then claiming PID 1.
- Evidence taken from `merged` instead of `upper` and `lower`.
- Not removing the cgroup, bridge or namespace after the lab (`check.sh --cleaned` fails).
