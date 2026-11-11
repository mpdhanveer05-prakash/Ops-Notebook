# C01-LAB06 Three sick VMs

> Lesson: [C01-L06 Snapshots, resources and fixing a misbehaving VM](../../lessons/L06_Snapshots_Resources_And_Fixing_A_Misbehaving_VM.md) · Tier: `local-vm` · Cost: free · About 75 minutes · Starts from a broken environment · Status: draft

## Objective

Three copies of your course VM have been "admitted" with problems. You get only what their users said. Diagnose each one from the symptom, fix it **without restoring any snapshot**, prove the fix from the user's point of view, and write an incident note for each. Finish by practising a snapshot restore on the original `c01-ubuntu`.

## Environment and cost

Your own computer with the hypervisor and the `c01-ubuntu` VM from C01-LAB05, including its `clean-install` snapshot. Free. Disk space: VirtualBox linked clones and Hyper-V differencing disks start at a few megabytes each; Hyper-V additionally exports one full copy of the `clean-install` disk (roughly the size of your VM's disk file, typically 10-15 GB). The disk-full fault does **not** consume real host space (lesson section 4.6 explains why).

## Prerequisites

- C01-LAB05 complete: `c01-ubuntu` exists and has the snapshot `clean-install`.
- Lesson C01-L06 sections 4.5-4.9 read (network modes, disks, error messages, the diagnosis routine and the incident note).
- At least 4 GB of free host RAM while one patient runs (start one patient at a time).

## Tools and versions

| Host | Scripts in this folder | Run them from |
|---|---|---|
| VirtualBox 7.x on Windows, Linux or Intel Mac | `setup.sh`, `check.sh`, `solution.sh`, `cleanup.sh` (use `vbox-common.sh`) | Linux/macOS Terminal, or **Git Bash** on Windows (installed with Git for Windows) |
| Hyper-V on Windows 11 Pro/Enterprise/Education | `hyperv-lab06.ps1 -Action setup / check / solution / cleanup / cleaned` | **Administrator** PowerShell |
| UTM on Apple Silicon | none: follow the [UTM checklist](#utm-checklist) | UTM window |

The VirtualBox scripts find `VBoxManage` on the `PATH`, in `C:\Program Files\Oracle\VirtualBox\` or in `/Applications/VirtualBox.app`. If yours is elsewhere, set `VBOXMANAGE=/full/path/to/VBoxManage` first. If your course VM has a different name, set `C01_VM=<name>`.

On Windows, PowerShell may refuse to run a downloaded script. Allow it for this window only with `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass`, which lasts until you close the window.

## What you will build

```text
c01-ubuntu ──snapshot clean-install──┬── c01-patient-a   (linked clone)  symptom: no internet
  (never changed by the scripts)     ├── c01-patient-b   (linked clone)  symptom: extremely slow
                                     └── c01-patient-c   (linked clone)  symptom: disk full
```

A **linked clone** stores only its differences from the snapshot, so three patients cost almost no disk space. Each patient has the same hostname (`c01-ubuntu`) and user as the original; that is fine because each sits behind its own NAT.

## Steps

### Step 1: admit the patients (setup)

Shut down `c01-ubuntu` (not required, but it keeps host RAM free). Then, from this folder:

```bash
# VirtualBox host: Linux/macOS Terminal or Git Bash on Windows
./setup.sh
```

```powershell
# Hyper-V host: administrator PowerShell
.\hyperv-lab06.ps1 -Action setup
```

**Expected (VirtualBox):**

```text
clone c01-patient-a (linked clone of c01-ubuntu at snapshot clean-install)
clone c01-patient-b (linked clone of c01-ubuntu at snapshot clean-install)
clone c01-patient-c (linked clone of c01-ubuntu at snapshot clean-install)

Setup done. Three patients are waiting in VirtualBox Manager:
...
```

The script ends by printing one command. **Start `c01-patient-c`, log in, open Terminal, type that command exactly, then shut `c01-patient-c` down.** This is the only fault you apply yourself; you will see it, so your job for patient C is to *prove* what is wrong with evidence and fix it, not to guess.

If `bash: ./setup.sh: Permission denied`, run `bash setup.sh` instead.

### Step 2: confirm the patients are sick

```bash
./check.sh          # VirtualBox
```
```powershell
.\hyperv-lab06.ps1 -Action check    # Hyper-V
```

**Expected:** several `FAIL` lines and `RESULT: 3 check(s) failed`. The check only reports *what* differs from the course VM; it does not tell you which symptom each failure causes. Do not fix anything from this output yet. Treat each patient as a ticket.

### Step 3: patient A, "The internet stopped working"

Start `c01-patient-a` only. Work through the diagnosis routine (lesson section 4.8) and write down each piece of evidence:

1. Reproduce: Firefox → any site.
2. Recent change? (Assume the user says "nothing".)
3. Check one layer at a time, starting inside the guest:

   ```bash
   # inside c01-patient-a
   ip -brief link
   ip -brief address
   ```
4. Then look at the VM's **network settings** in the hypervisor (VirtualBox: Settings → Network → Adapter 1 → Advanced; Hyper-V: Settings → Network Adapter; or the network icon in the VM window's status bar).
5. Fix the cause, then **verify from the user's view**: Firefox loads a page and `wget -q --spider https://ubuntu.com && echo "internet OK"` prints `internet OK`.

### Step 4: patient B, "Everything is incredibly slow"

Start `c01-patient-b` only (it may take minutes to reach the desktop; that is the symptom). Gather evidence inside the guest (System Monitor → Resources, or Terminal):

```bash
# inside c01-patient-b
nproc
free -h
```

Compare with your VM record from C01-LAB05. Also watch the **host** (Task Manager → Performance, or Activity Monitor) while the patient runs: is the host struggling, or only the guest? Shut down, fix the settings, start again and verify that `nproc` and `free -h` match your record and the desktop is responsive.

### Step 5: patient C, "Not enough free disk space"

Start `c01-patient-c`. Find out how full the disk is and *what* is using the space, from the top down:

```bash
# inside c01-patient-c
df -h /
sudo du -xh --max-depth=1 / 2>/dev/null | sort -h | tail -n 5
```

Follow the biggest directory down with the same `du` command (for example on `/var`, then `/var/log`) until you find the culprit. Confirm with `ls -lh <file>`. Decide whether the file is safe to delete (what is it? who writes it?), then remove it and verify that `df -h /` shows normal usage and Software Updater runs.

### Step 6: incident notes

Write one incident note per patient using the template in lesson section 4.9: summary, impact, timeline, evidence, cause, fix, verification, prevention. Two to six lines per heading is plenty.

### Step 7: final check

Run `./check.sh` (or `-Action check`) again.

**Expected:**

```text
PASS course VM c01-ubuntu exists
PASS c01-ubuntu still has snapshot clean-install
PASS c01-patient-a adapter 1 attached to nat, like the course VM
PASS c01-patient-a adapter 1 cable connected
...
RESULT: all host-side checks passed
```

### Step 8: practise a restore on the original

1. Start `c01-ubuntu`, create a file on its desktop called `before-restore.txt`, and change the wallpaper.
2. Shut it down and **restore** the snapshot `clean-install` (VirtualBox: Snapshots → select `clean-install` → **Restore**, and untick "create a snapshot of the current machine state"; Hyper-V: right-click the checkpoint → **Apply**; UTM: Snapshots tab → **Restore**).
3. Start it: the file and the wallpaper change are gone. Write one sentence in your notebook about what a restore throws away.

## Validation

Your lab is complete when:

- [ ] `check.sh` / `-Action check` ends with `RESULT: all host-side checks passed`.
- [ ] Inside `c01-patient-a`: `internet OK`.
- [ ] Inside `c01-patient-b`: `nproc` and `free -h` match your VM record, and the desktop is responsive.
- [ ] Inside `c01-patient-c`: `df -h /` shows Use% below 90%.
- [ ] Three incident notes exist, each naming the evidence that proved the cause.
- [ ] `c01-ubuntu` was restored to `clean-install` and you recorded what the restore discarded.
- [ ] No patient was "fixed" by restoring a snapshot or by deleting and re-cloning it.

The scripts check what the host can see (VM settings); the guest-side items and the notes are checked by you against this list.

## UTM checklist

UTM has no scripting interface used in this course, so you create and break the patients by hand (you will know the host-side faults; focus on gathering evidence from inside the guest as if you did not):

1. Shut down `c01-ubuntu`. Right-click it → **Clone** three times; rename the clones `c01-patient-a`, `c01-patient-b`, `c01-patient-c`. (On an APFS disk the copies share unchanged data, so they use little extra space at first.)
2. **Patient A:** Edit → **Network** → remove the network device (or set its mode to **Host Only**, which has no internet). Save.
3. **Patient B:** Edit → **System** → Memory **1024 MB**, CPU Cores **1**. Save.
4. **Patient C:** start it, run the `fallocate` command from Step 1 in its Terminal, shut it down.
5. Diagnose and fix as in Steps 3-6. Health check by hand: each patient's Edit window matches `c01-ubuntu` (network device present in **Shared Network** mode, same memory and cores), plus the guest-side checks under Validation.
6. Cleanup: right-click each patient → **Delete**.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL VBoxManage not found` | VirtualBox not on PATH | Set `VBOXMANAGE` to the full path of VBoxManage |
| `FAIL VM 'c01-ubuntu' has no snapshot called 'clean-install'` | Snapshot named differently or missing | Rename it in the Snapshots view, or take it as in C01-LAB05 step 10 |
| `VBoxManage: error: ... is already locked for a session` | The VM is running or its settings window is open | Close the settings window or power the VM off, then rerun |
| `skip fault for c01-patient-b: VM is running` | You started the patient before setup finished | Power it off and rerun `./setup.sh` (it skips existing clones and re-applies the faults) |
| Hyper-V: `New-VM` or `Export-VMSnapshot` "access denied" | PowerShell not running as administrator | Open Terminal (Admin) |
| Hyper-V patient shows "No operating system was loaded" | The new VM's firmware did not find Ubuntu's boot entry | Settings → Firmware: make the hard drive the first boot device; if still failing, run `-Action cleanup` and report it in your notes |
| Patient B so slow it never reaches the desktop | That is the fault | Shut it down from the hypervisor (VirtualBox: Close → **Send the shutdown signal**, or **Power off**), fix the settings |
| `fallocate: fallocate failed: No space left on device` | The disk was already almost full, or you ran the command twice | Delete `/var/log/brewbase-sync.log` and run it once |
| Patient C login loops back to the login screen | So little space that the desktop cannot write its session files | Press Ctrl+Alt+F3 (VirtualBox: Host+F3) for a text login, fix the disk there, then Ctrl+Alt+F2 or F1 to return |

## Cleanup

```bash
./cleanup.sh            # VirtualBox
./check.sh --cleaned    # expect PASS for every line
```

```powershell
.\hyperv-lab06.ps1 -Action cleanup
.\hyperv-lab06.ps1 -Action cleaned
```

The cleanup removes the three patients and their disk files (Hyper-V also deletes the exported base copy). `c01-ubuntu` and `clean-install` are left untouched. Keep your incident notes.

## Stretch goals

- Before cleanup, grow `c01-patient-c`'s virtual disk by 5 GB (VirtualBox: File → Tools → Virtual Media Manager, or `VBoxManage modifymedium disk <path> --resize <MB>`; Hyper-V: `Resize-VHD`). Inside the guest, compare `lsblk` (the disk) with `df -h /` (the filesystem) and explain the difference. Growing the filesystem itself is C02-L15. Because the patient's disk is a linked clone's differencing image, your hypervisor may refuse the resize; if it does, record the exact error message and explain it, which is just as useful.
- Export `c01-patient-a` to an OVA file (lesson section 7.4), note its size, then delete the OVA.
- Run `./setup.sh` again after cleanup and ask a friend to apply one extra fault of their choice in the hypervisor settings, without telling you what. Diagnose it.
