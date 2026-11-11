#!/usr/bin/env bash
# C01-LAB02 reference solution (Linux host path).
# Collects the hardware inventory with standard tools, then applies the lab's
# sizing rules to write a VM plan. Writes only inside the lab folder.
set -euo pipefail

LAB_DIR="${C01_LAB02_DIR:-$HOME/c01-lab02}"
mkdir -p "$LAB_DIR"

# ---------- inventory ----------
cpu_model="$(lscpu | sed -n 's/^[[:space:]]*Model name:[[:space:]]*//p' | head -n 1)"
cpu_model="${cpu_model:-unknown}"
cpu_arch="$(uname -m)"
cpu_threads="$(nproc)"
# Unique (core, socket) pairs = physical cores; works for hybrid CPUs too.
cpu_cores="$(lscpu -p=CORE,SOCKET | grep -v '^#' | sort -u | wc -l | tr -d ' ')"
ram_total_mib="$(awk '/^MemTotal:/ {print int($2 / 1024)}' /proc/meminfo)"

# Find the disk that holds the root filesystem; fall back to the first disk.
root_src="$(findmnt -n -o SOURCE / 2>/dev/null || true)"
disk_line=""
if [ -n "$root_src" ]; then
  disk_line="$(lsblk -P -s -o NAME,TYPE,ROTA,TRAN "$root_src" 2>/dev/null | grep 'TYPE="disk"' | tail -n 1 || true)"
fi
if [ -z "$disk_line" ]; then
  disk_line="$(lsblk -P -d -o NAME,TYPE,ROTA,TRAN | grep 'TYPE="disk"' | head -n 1 || true)"
fi
rota="$(printf '%s\n' "$disk_line" | sed -n 's/.*ROTA="\([^"]*\)".*/\1/p')"
tran="$(printf '%s\n' "$disk_line" | sed -n 's/.*TRAN="\([^"]*\)".*/\1/p')"
if [ "$tran" = "nvme" ]; then
  disk_type="NVMe SSD"
elif [ "$rota" = "0" ]; then
  disk_type="SSD (${tran:-unknown bus})"
elif [ "$rota" = "1" ]; then
  disk_type="HDD or virtual disk (${tran:-unknown bus})"
else
  disk_type="unknown"
fi
disk_free_gib="$(df -P -k "$HOME" | awk 'NR == 2 {print int($4 / 1048576)}')"

gpu="$(lspci 2>/dev/null | grep -iE 'vga|3d|display' | head -n 1 | cut -d ' ' -f 2- || true)"
gpu="${gpu:-none detected}"
network="$(ip -br link 2>/dev/null | awk '$1 != "lo" {print $1}' | paste -sd ',' - || true)"
network="${network:-none detected}"

if [ "$cpu_arch" = "x86_64" ]; then
  if grep -qE '(vmx|svm)' /proc/cpuinfo; then virtualisation="yes"; else virtualisation="no"; fi
else
  virtualisation="unknown"
fi

cat > "$LAB_DIR/inventory.txt" <<EOF
cpu_model: $cpu_model
cpu_arch: $cpu_arch
cpu_cores: $cpu_cores
cpu_threads: $cpu_threads
ram_total_mib: $ram_total_mib
disk_type: $disk_type
disk_free_gib: $disk_free_gib
gpu: $gpu
network: $network
virtualisation: $virtualisation
EOF

# ---------- sizing rules (README "Step 6") ----------
reasons=""
half_threads=$(( cpu_threads / 2 ))
vm_vcpus=$(( half_threads > 4 ? 4 : half_threads ))
if [ "$vm_vcpus" -lt 2 ]; then
  reasons="${reasons}fewer than 4 logical processors; "
  vm_vcpus=1
fi

half_ram=$(( ram_total_mib / 2 ))
leave_room=$(( ram_total_mib - 3584 ))
small_host=$(( leave_room < 4096 ? leave_room : 4096 ))
ram_max=$(( half_ram > small_host ? half_ram : small_host ))
if [ "$ram_max" -ge 4096 ]; then
  vm_ram_mib=4096
else
  reasons="${reasons}not enough RAM for a 4 GiB desktop VM; "
  vm_ram_mib=$(( ram_max < 2048 ? ram_max : 2048 ))
fi

if [ "$disk_free_gib" -ge 35 ]; then
  vm_disk_gib=$(( disk_free_gib - 10 ))
  if [ "$vm_disk_gib" -gt 40 ]; then vm_disk_gib=40; fi
else
  reasons="${reasons}less than 35 GiB free disk; "
  vm_disk_gib=10
fi

if [ -n "$reasons" ]; then
  fallback="yes"
  justification="Fallback needed: ${reasons}use Multipass with Ubuntu Server (no desktop) or free up resources first."
else
  fallback="no"
  justification="$vm_vcpus of $cpu_threads threads, $vm_ram_mib of $ram_total_mib MiB RAM and a $vm_disk_gib GiB dynamically allocated disk with $disk_free_gib GiB free leave the host enough to keep working."
fi

cat > "$LAB_DIR/vm-plan.txt" <<EOF
vm_vcpus: $vm_vcpus
vm_ram_mib: $vm_ram_mib
vm_disk_gib: $vm_disk_gib
iso_arch: $( [ "$cpu_arch" = "aarch64" ] && echo arm64 || echo amd64 )
fallback: $fallback
justification: $justification
EOF

echo "Wrote $LAB_DIR/inventory.txt and $LAB_DIR/vm-plan.txt"
cat "$LAB_DIR/inventory.txt" "$LAB_DIR/vm-plan.txt"
