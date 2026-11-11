# C01-L06 Knowledge check: answers

1. **b) Restore (apply) the snapshot.** Restore discards everything written since the snapshot and returns the VM to that point. Delete (a) does the opposite: it merges the snapshot away and keeps your current state. Taking a new snapshot (c) or cloning (d) undoes nothing.

2. **Any three of these:**
   - The host's disk fails, or the laptop is lost or stolen: the snapshots are files in the same folder on the same disk.
   - The VM is deleted (by accident or to free space): its snapshots are deleted with it.
   - The base virtual disk file is corrupted: snapshots are only lists of *differences* from that file, so they are useless without it.
   - Ransomware or a careless clean-up encrypts or deletes the VM folder on the host.
   - They restore Friday's snapshot on Thursday and lose six days of work that was never copied anywhere.
   A backup is a copy somewhere else (another disk, another device, cloud storage) that survives all of these.

3. **Yes, the host will swap.** VMs: 6 + 4 + 4 = 14 GB. Host needs: 4 GB. Total demand: 18 GB against 16 GB of RAM, **2 GB over**. Prediction: Windows/macOS starts paging; the learner sees memory near 100% and the disk constantly busy in Task Manager / Activity Monitor; the host, the browser and **all three** VMs become slow, including the one whose RAM was "increased". On Hyper-V the last VM may simply refuse to start with *Not enough memory in the system to start the virtual machine*. Fix: run fewer VMs at once or return `c01-ubuntu` to 4 GB and the others to their planned sizes.

4. **The hypervisor-settings layer (the virtual cable or adapter).** `NO-CARRIER` means the guest's network card is up but sees no signal, which in a VM means the cable is disconnected or the adapter is not connected to anything. Look at VirtualBox Settings → Network → Adapter 1 → Advanced → **Cable Connected** (or the VM window's Devices → Network menu), Hyper-V Settings → Network Adapter → **Virtual switch** (must not be *Not connected*), or UTM's Network device. Verify from the user's point of view: `ip -brief link` shows `UP`, `ip -brief address` shows an address (10.0.2.15 on VirtualBox NAT), `wget -q --spider https://ubuntu.com && echo "internet OK"` prints `internet OK`, and Firefox loads a page.

5. **Top-down with `df` and `du`:**
   1. `df -h /` confirms which filesystem is full and how full.
   2. `sudo du -xh --max-depth=1 / 2>/dev/null | sort -h | tail -n 5` lists the largest top-level directories.
   3. Repeat `du` on the largest one (for example `/var`, then `/var/log`) until you reach a single file or directory.
   4. `ls -lh <file>` confirms its size and date; find out what writes it (its name and location usually tell you; C02 teaches more tools).
   5. Only then remove or truncate it (or fix what writes it), and verify with `df -h /` and by running Software Updater again.
   Deleting random large files risks breaking the system and does not explain the cause.

6. **Only the outer layer grew.** `lsblk` shows the *disk* (the virtual disk the hypervisor provides), which is now 40 GB. `df -h /` shows the *filesystem* inside a partition on that disk; the partition and the ext4 filesystem are still 30 GB, so the extra 10 GB is unallocated space at the end of the disk. Nothing is broken. To use the space, grow the partition and then the filesystem from inside the guest (C02-L15).

7. **Search for `VERR_SVM_DISABLED`.** It is the most specific code and the line it sits in explains the problem: AMD's hardware virtualisation (AMD-V, called SVM Mode in firmware) is switched off in the firmware, or is being held by another hypervisor on the host. Enable SVM Mode in the UEFI settings (C01-L05 4.2); on Windows, also remember VirtualBox works through Hyper-V when that is on. `E_FAIL (0x80004005)` is a generic failure code shared by hundreds of problems, so it tells you almost nothing.

8. **Because the patients are linked clones.** Each patient's disk is a differencing disk whose parent is the frozen disk at `clean-install`. If that snapshot were deleted, its contents would be merged into `c01-ubuntu`'s current disk, which is fine for `c01-ubuntu` (deleting a snapshot never changes the current state) but leaves the patients without the parent their differences refer to. That is why VirtualBox will not delete a snapshot while linked clones depend on it.

9. **You no longer know which change fixed it**, so the incident note cannot state the real cause or a precise fix, and one of the other two changes may have created a new problem or wasted resources. You should have changed one setting at a time, checking the symptom after each change; if you have already changed three, put two back one at a time to find which one mattered, then record that.
