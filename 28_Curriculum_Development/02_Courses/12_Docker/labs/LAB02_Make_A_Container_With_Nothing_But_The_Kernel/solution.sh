#!/usr/bin/env bash
# C12-LAB02 reference solution: overlay + cgroup + network namespace + one command that starts the "container".
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab02}"
if [ "$(id -u)" -ne 0 ]; then SUDO=sudo; else SUDO=""; fi
CG=/sys/fs/cgroup/c12lab02
NS=c12lab02
BR=br-c12l2
M="$LAB_DIR/merged"
[ -d "$LAB_DIR/lower/bin" ] || { echo "run setup.sh first" >&2; exit 1; }

# 1. overlay root
if ! mountpoint -q "$M"; then
  $SUDO mount -t overlay overlay -o "lowerdir=$LAB_DIR/lower,upperdir=$LAB_DIR/upper,workdir=$LAB_DIR/work" "$M"
fi
# 2. cgroup with a 64 MiB memory limit
$SUDO mkdir -p "$CG"
$SUDO sh -c 'echo "+memory +cpu +pids" > /sys/fs/cgroup/cgroup.subtree_control' 2>/dev/null || true
echo 67108864 | $SUDO tee "$CG/memory.max" >/dev/null
echo 0        | $SUDO tee "$CG/memory.swap.max" >/dev/null
echo "50000 100000" | $SUDO tee "$CG/cpu.max" >/dev/null
echo 64       | $SUDO tee "$CG/pids.max" >/dev/null
# 3. network namespace, bridge and veth pair
$SUDO ip netns add "$NS" 2>/dev/null || true
if ! ip link show "$BR" >/dev/null 2>&1; then
  $SUDO ip link add "$BR" type bridge
  $SUDO ip addr add 192.168.77.1/24 dev "$BR"
  $SUDO ip link set "$BR" up
  $SUDO ip link add vh-c12l2 type veth peer name vc-c12l2
  $SUDO ip link set vh-c12l2 master "$BR"
  $SUDO ip link set vh-c12l2 up
  $SUDO ip link set vc-c12l2 netns "$NS"
  $SUDO ip netns exec "$NS" ip addr add 192.168.77.2/24 dev vc-c12l2
  $SUDO ip netns exec "$NS" ip link set vc-c12l2 up
  $SUDO ip netns exec "$NS" ip link set lo up
fi
# 4. start the container: join the cgroup, enter the netns, unshare pid/mount/uts/ipc, chroot into the overlay
$SUDO sh -c "echo \$\$ > $CG/cgroup.procs; exec ip netns exec $NS unshare --fork --pid --mount --uts --ipc sh $LAB_DIR/run_container.sh $M" > "$LAB_DIR/results.txt"
cat "$LAB_DIR/results.txt"
echo "--- host view"
echo "host hostname: $(hostname)"
cat "$CG/memory.events"
