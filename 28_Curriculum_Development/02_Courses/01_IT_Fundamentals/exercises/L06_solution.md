# C01-L06 Practical assignment: reference solution

Open only after you have a complete answer of your own.

## 1. Layer by layer

| Layer | Evidence | What it says |
|---|---|---|
| Host | Memory 7.8/7.9 GB (98%), disk active 100% | The host is out of RAM and paging to disk |
| Host | 9 GB free on a 120 GB SSD | Below the 10 GB minimum; dynamic disks and snapshot merges have little room |
| Hypervisor settings | 6,144 MB RAM on an 8,192 MB host | Leaves 8,192 − 6,144 = **2,048 MB** for Windows, half of the 4,096 MB it needs: RAM over-commitment |
| Hypervisor settings | 6 vCPUs on 8 logical processors | Far above the "at most half" rule (4); when the VM is busy, Windows and the VM compete for CPU |
| Hypervisor settings / files | 3 snapshots, 3-8 months old; folder 71 GB for a guest using 31 GB | About **40 GB** of the folder is old differencing data that snapshots keep alive |
| Guest | `nproc` 6, `free -h` total 5.8Gi, available 3.9Gi | The guest itself has plenty: the slowness is not a starved guest, it is a starved host |
| Guest | `df -h /` 56% used | The guest disk is fine; "can't download" is not a guest disk-full problem |
| Guest / network | `wget` exit status 4 (network failure) | Not yet explained: re-test after the host recovers |

## 2. Causes and symptoms

- **Symptoms:** five-minute login; update tool cannot download.
- **Cause 1 (main): RAM over-commitment.** Friday's change left Windows 2 GB, so the host pages constantly; every VM operation waits for the disk. This explains the slow login.
- **Cause 2: excessive vCPUs.** 6 of 8 logical processors makes contention worse during builds.
- **Cause 3: old snapshots filling the host disk.** About 40 GB held by snapshots, leaving 9 GB free; the paging file and the VM's growing disk compete for that space.
- **Open question: network.** The `wget` failure may be a side effect (timeouts on a thrashing host) or a separate fault. It must be re-tested, not assumed.

## 3. Fixes in order, with predictions

1. **Shut the VM down** (CPU and RAM can only be changed while it is off). Host prediction: memory use drops by about 6 GB and disk activity falls immediately, confirming cause 1.
2. **Set RAM to 3,072 MB and vCPUs to 2** (the course sizing for an 8 GB host). Host: about 5 GB left for Windows, no paging. Guest: less RAM than before, but responsive, because it is no longer waiting on the host's disk.
3. **Free some host disk space first** (empty the Recycle Bin, move large downloads elsewhere), because merging snapshots can temporarily need extra space. Then **delete the snapshots** `test`, `pre-upgrade` and `fresh-install` (delete merges; it does not restore). Host: the VM folder shrinks towards the guest's real usage over time; free space recovers well above 10 GB. Guest: no visible change, which is the point.
4. **Start the VM and verify as the user:** login takes seconds; build speed acceptable; then **re-test the network**: `wget -q --spider https://ubuntu.com && echo "internet OK"`. If it still fails, check `ip -brief link` (NO-CARRIER?), the adapter's cable/mode in Settings → Network, and whether the host itself can load the page (VPN, Wi-Fi).
5. **Take one new, named snapshot** (for example `fixed-2026-11-16`) once everything works, and record it with a deletion date.

Accept 4,096 MB if the answer says Tom must close other heavy programs, and 3 vCPUs if justified; not more than 4.

## 4. Explanation for Tom (example)

> Your three snapshots are stored in the same folder, on the same SSD, as the VM itself, and they only work together with its main disk file; if the SSD failed or the folder was deleted, all of them would disappear together. They are an "undo" button, not a backup. For a real backup, copy your project files out of the VM regularly (or export the VM while it is shut down) to another disk or a cloud folder.

## 5. Incident note (example)

```text
Incident: Developer VM tom-dev unusable after resource change   Date: 2026-11-16  Author: <you>
Summary:      Tom's Ubuntu VM took ~5 minutes to log in and its update tool could not
              download anything after its settings were changed on Friday.
Impact:       One developer unable to work for Friday afternoon and Monday morning.
Timeline:     Fri: RAM raised to 6 GB and vCPUs to 6. Mon 08:30 reported.
              09:10 cause identified. 09:40 fixed and verified.
Evidence:     Host Task Manager: memory 98%, disk 100% active. VM: 6144 MB / 6 vCPUs on an
              8 GB, 8-thread host. Host disk 9 GB free; VM folder 71 GB vs 31 GB used in
              guest; 3 snapshots aged 3-8 months. Guest free -h healthy (3.9Gi available).
Cause:        The VM was given 6 GB of the host's 8 GB, leaving Windows 2 GB, so the host
              paged continuously. 6 vCPUs added CPU contention. Old snapshots held ~40 GB,
              leaving the host disk nearly full.
Fix:          VM set to 3072 MB and 2 vCPUs. Host space freed; all three old snapshots
              deleted (merged). New snapshot fixed-2026-11-16 taken.
Verification: Login in under 30 s; host memory ~70%, disk mostly idle; wget --spider
              https://ubuntu.com printed OK (network failure was a side effect).
Prevention:   1) Size VMs from the team build sheet; record any change in the VM record.
              2) Snapshots get a name, an owner and a delete-by date; review monthly.
              3) Keep project work in Git or a synced folder outside the VM, not only in snapshots.
```

If the learner's network re-test failed in their scenario, an equally good note leaves the network as a separate follow-up item with the checks planned.

## Marking notes

- Must have: the RAM arithmetic (2 GB left), the vCPU over-sizing, the snapshot/disk-space link, and fixes that *delete* rather than restore snapshots.
- Must treat the `wget` failure as evidence to re-check, not ignore it or invent a cause without evidence.
- Deduct for "give the VM more RAM/CPU" as a fix, for restoring `fresh-install` (it would destroy eight months of work), or for a note that blames Tom.
