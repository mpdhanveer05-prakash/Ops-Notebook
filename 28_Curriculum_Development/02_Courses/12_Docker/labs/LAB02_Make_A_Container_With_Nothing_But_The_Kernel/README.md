# C12-LAB02 Make a container with nothing but the kernel

> Lesson: [C12-L02 Building a container by hand with namespaces, cgroups and overlayfs](../../lessons/L02_Building_A_Container_By_Hand_With_Namespaces_Cgroups_And_Overlayfs.md) · Tier: `local-vm` · Cost: free · About 75 to 90 minutes · Status: draft

## Objective

Build a "container" from kernel features only: a BusyBox shell in new PID, mount, UTS and IPC namespaces, inside a network namespace wired to a Linux bridge, on an overlayfs root, limited to 64 MiB of memory. Prove the isolation, the limit and copy-on-write, then clean up completely.

## Environment and cost

An Ubuntu 24.04 VM you may break (Multipass, VirtualBox, Hyper-V, a cloud VM or a spare machine) with `sudo`. Linux only: namespaces, cgroups and overlayfs do not exist on macOS or Windows (WSL2 with a recent kernel is possible but not tested). Free. Internet access is needed once if `busybox-static` or `iproute2` is missing (`setup.sh` installs them with `apt`). **Do not run this on a machine that matters:** it mounts filesystems and creates a bridge as root.

**Authoring note:** the scripts were syntax-checked (`bash -n`, ShellCheck) but the namespace, cgroup and overlay commands were written on a machine without a Linux kernel and have **not** been executed. If a command behaves differently on your VM, treat that as a finding and tell the course maintainers.

## Prerequisites

C12-L01 and C12-L02 read; C02-L10 and C02-L14.

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Ubuntu | 24.04 LTS | cgroup v2 by default |
| util-linux (`unshare`, `nsenter`, `lsns`) | the version in Ubuntu 24.04 | namespaces |
| iproute2 (`ip`) | the version in Ubuntu 24.04 | netns, veth, bridge |
| busybox-static | the version in Ubuntu 24.04 | provides sh, ps, ping, dd for the root filesystem |

## What you will build (sketch)

```text
host                                            container (netns c12lab02)
br-c12l2 192.168.77.1/24 --[vh-c12l2|vc-c12l2]-- 192.168.77.2/24
overlay: lower (BusyBox) + upper (writes) + work -> merged (the container's /)
cgroup /sys/fs/cgroup/c12lab02: memory.max 64 MiB, cpu.max 50%, pids.max 64
```

## Steps

1. **Prepare the layers.** `bash setup.sh`. It checks for cgroup v2 and overlayfs, installs missing tools, and builds `~/c12-lab02/lower` (a BusyBox root filesystem with two marker files and `/inside.sh`), plus empty `upper`, `work` and `merged`.
2. **Mount the overlay** (lesson 7.3):
   ```bash
   cd ~/c12-lab02
   sudo mount -t overlay overlay -o lowerdir=$PWD/lower,upperdir=$PWD/upper,workdir=$PWD/work $PWD/merged
   ls merged
   ```
   Expected: `bin  dev  etc  inside.sh  proc  sys  tmp`.
3. **Create the cgroup** (lesson 7.2) at `/sys/fs/cgroup/c12lab02` with `memory.max=67108864`, `memory.swap.max=0`, `cpu.max=50000 100000`, `pids.max=64`. Enable controllers first in `/sys/fs/cgroup/cgroup.subtree_control` if `memory.max` does not appear.
4. **Create the network** (lesson 7.4) using the names the checker expects: namespace `c12lab02`, bridge `br-c12l2` at `192.168.77.1/24`, veth pair `vh-c12l2` (on the bridge) and `vc-c12l2` (in the namespace, `192.168.77.2/24`, up, with `lo` up).
5. **Start the container.** Capture its output:
   ```bash
   sudo sh -c "echo \$\$ > /sys/fs/cgroup/c12lab02/cgroup.procs; \
     exec ip netns exec c12lab02 unshare --fork --pid --mount --uts --ipc \
     sh $HOME/c12-lab02/run_container.sh $HOME/c12-lab02/merged" > ~/c12-lab02/results.txt
   cat ~/c12-lab02/results.txt
   ```
   `run_container.sh` mounts `/proc`, sets the hostname and `chroot`s into the overlay; `inside.sh` prints facts, changes `/etc/motd`, deletes `/etc/deleteme`, and finally tries to allocate about 190 MiB. Expected shape:
   ```text
   pid1=1
   hostname=brewbox
   motd_before=lower layer
   motd_after=changed by the container
   ping_gateway=ok
   ps_lines=<a small number>
   hog_status=137
   ```
6. **Look from the host.**
   ```bash
   cat /sys/fs/cgroup/c12lab02/memory.events       # oom_kill is greater than 0
   cat ~/c12-lab02/lower/etc/motd                   # still: lower layer
   cat ~/c12-lab02/upper/etc/motd                   # the changed copy
   ls -l ~/c12-lab02/upper/etc                      # deleteme is a character device 0, 0
   ```
7. **Write `~/c12-lab02/explain.md`** (150 to 250 words) as in the lesson assignment.
8. **Check, then clean up.** `bash check.sh`; then `bash cleanup.sh` and `bash check.sh --cleaned`.

`bash solution.sh` performs steps 2 to 6 for you; use it after your own attempt.

## Validation

`bash check.sh` verifies, from `results.txt` and the host: PID 1 inside, hostname `brewbox` differing from the host, reachability of `192.168.77.1`, a small `ps` listing, hog exit status 137, `oom_kill` greater than 0 in `memory.events`, `memory.max` of 67108864, `lower/etc/motd` unchanged, `upper/etc/motd` changed, a whiteout character device for `deleteme` in `upper`, and `deleteme` still present in `lower`. It does not read `explain.md`; use the rubric in `exercises/L02_solution.md`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| setup says cgroup v2 is required | host runs cgroup v1 | use Ubuntu 22.04 or newer |
| `hog_status=0` and no `oom_kill` | the process was not in the cgroup, or `memory.max` not set | read `cgroup.procs` while it runs; re-check step 3 |
| `ping_gateway=fail` | veth end inside is down, or no address | `sudo ip netns exec c12lab02 ip -br addr` |
| `ps_lines` large | `/proc` not remounted in the new namespace | run through `run_container.sh` (it mounts `/proc` after `unshare --mount`) |
| `mount: ... invalid argument` for overlay | non-empty work directory or relative paths | recreate `work`, use absolute paths |
| nothing in `upper` after the run | edits made in `lower` instead of through the container | re-run step 5 on a fresh overlay (`cleanup.sh`, `setup.sh`) |

## Cleanup

`bash cleanup.sh` kills anything left in the cgroup, removes the cgroup, the network namespace and the bridge, unmounts the overlay and deletes `~/c12-lab02`. Verify with `bash check.sh --cleaned`.

## Stretch goals

- Add `--user --map-root-user` to `unshare` and observe what changes (you may need to relax the AppArmor restriction on a throwaway VM).
- Start a second container on the same bridge with address `192.168.77.3` and ping between the two.
- Replace `chroot` with `pivot_root` and explain what becomes unreachable.
- Use `nsenter --target <pid> --net --pid` from another terminal to run `ip -br addr` in the running container's namespaces.
