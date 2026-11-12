# C02-LAB05 Repair a broken release directory

> Lesson: [C02-L05 Working with files, text and archives](../../lessons/L05_Working_With_Files_Text_And_Archives.md) · Tier: `local-vm` · Cost: free · 60-90 minutes · Status: draft · **Troubleshooting lab (broken start)**

## Objective

A setup script installs a fake **brewbase-web** release tree under `/srv/brewbase-web`, with a `current` symlink pointing at the live release, and then breaks it. You receive only a ticket: *"the site still serves the old menu"*. Find and fix every cause, archive the old releases as requested, and write an incident note. A check script verifies the symlink target, the configuration checksum, the clean-up, the free space and the archive contents.

## Environment and cost

ubu1 (Ubuntu Server 24.04, C02-L02); the same scripts work on rocky1. Free. You need `sudo` (the tree lives in `/srv`, owned by root) and about **2.5 GB free** in `/` (`df -h /`), because one fault is 2 GiB of stray files. If you are short of space, run setup with smaller stray files: `C02_LAB05_STRAY_MB=200 bash setup.sh`.

**Take a snapshot first** (`before-lab05`, C02-L02 section 4.6) as a professional habit, but **do not restore it to fix the lab**: restoring is not repairing.

## Prerequisites

- C02-L05 read, especially sections 4.3 (names starting with `-`), 4.4 (links and the atomic switch), 4.5 (`find`), 4.10 (archives) and 5 (the fault table).
- The course labs in `~/c02-labs` on ubu1 (C02-LAB02 step D1).

## Tools and versions

| Tool | Written against | Used for |
|---|---|---|
| coreutils | 9.4 (Ubuntu 24.04), 8.32 (Rocky 9) | `ls`, `readlink`, `ln`, `mv -T`, `cp`, `rm`, `du`, `df`, `sha256sum` |
| findutils | 4.9 / 4.8 | `find -xtype l`, `-mmin`, `-newer`, `-size` |
| tar, gzip | GNU tar 1.35 / 1.34 | The archive |
| `diff`, `grep`, `less`, `tail` | Preinstalled | Evidence |

## What you will build (sketch)

The healthy design the setup started from (see the lesson's Figure C02-D04):

```text
/srv/brewbase-web/
├── current -> releases/20261112-2     ← what bin/show-menu (the "site") reads
├── releases/20261028/  20261105/  20261112-2/   (public/ config/app.conf VERSION)
├── shared/  tmp/  backups/  fallback/menu.html
├── archive/                           ← old-releases.tar.gz goes here
├── bin/show-menu                      ← prints the menu the site is serving
└── deploy.log
```

What you will find instead is for you to discover.

## Steps

### Step 1: set up and read the ticket

```bash
# ubu1
cd ~/c02-labs/LAB05_Repair_A_Broken_Release_Directory
bash setup.sh
```

The script asks for your `sudo` password, builds the tree, breaks it, and prints:

```text
=== Ticket BB-2214 (Priority 2) ===================================================
"Yesterday's release was supposed to put the winter menu live, but the site still
 serves the old autumn menu. The deploy job also complained about disk space, and
 the nightly tmp cleanup keeps failing. Please fix the release, tidy up, and archive
 the old releases (20261028 and 20261105) into /srv/brewbase-web/archive/
 old-releases.tar.gz before removing them. Don't touch release 20261112-2's menus."
=====================================================================================
```

Confirm the symptom yourself, and confirm that the checker sees a broken system:

```bash
/srv/brewbase-web/bin/show-menu
bash check.sh
```

```text
(release not readable: serving the cached fallback menu)
<!doctype html>
<title>Brewbase autumn menu</title>
<h1>Brewbase autumn menu</h1>
<ul><li>Pumpkin spice latte</li><li>Masala chai</li></ul>
FAIL current points to 'releases/20261112-1', which is not the existing releases/20261112-2
PASS releases/20261112-2/public/menu-winter.html is intact
FAIL releases/20261112-2/config/app.conf is not the release's original configuration
FAIL bin/show-menu still serves: Brewbase autumn menu
...
RESULT: 7 check(s) failed
```

### Step 2: open an incident note

Create `~/notes/lab05-incident.md` and keep a timeline as you work (`HH:MM what I checked or changed: what I saw`). Use the template at the end of this README.

### Step 3: diagnose, then fix

You have a symptom and four hidden faults. Work from evidence; change one thing at a time and re-run `bin/show-menu` (and `bash check.sh`) after each fix. The questions below point you at the evidence without giving the answers; the lesson's section 5 fault table tells you which tool reveals which kind of fault.

1. **What does the site read, and does it exist?** `cd /srv/brewbase-web`, then `ls -la`, `ls -l current`, `readlink -f current`, `ls releases`. Read `deploy.log` from the end: `tail -n 6 deploy.log`. Which release *should* be live? Fix the link **atomically** (lesson section 4.4); you need `sudo` because root owns the tree.
2. **The link is fixed but the menu is still autumn?** Look at what the release is configured to serve: `cat current/config/app.conf`. Compare with what the release ships in `current/public/`. Someone changed this file recently (the log says so). Find copies of it under `/srv` changed in the last day, with their times: `sudo find /srv -name 'app.conf*' -mmin -1440 -ls`. Which one is the release's own configuration? Use `diff` before you copy anything.
3. **The tmp clean-up keeps failing.** `ls -la shared/tmp`. What does `rm -v *` expand to in that directory? Remove the problem safely (lesson section 4.3).
4. **Where did the disk space go?** `df -h /`, then `sudo du -sh /srv/brewbase-web/*`. Does that add up? What does `*` not match? Find files over 100 MiB anywhere in the tree. Are they part of any release? Remove what is stray, and check `df -h /` again.
5. **Archive the old releases** as the ticket asks: create `archive/old-releases.tar.gz` containing `releases/20261028` and `releases/20261105` (run tar from `/srv/brewbase-web` so the paths start with `releases/`), **list it** with `tar -tzf` to prove both releases are in it, and only then remove the two directories.

After each fix, `bash check.sh` should show one more `PASS`.

### Step 4: confirm

```bash
/srv/brewbase-web/bin/show-menu
cd ~/c02-labs/LAB05_Repair_A_Broken_Release_Directory && bash check.sh
```

```text
<!doctype html>
<title>Brewbase winter menu</title>
<h1>Brewbase winter menu</h1>
<ul><li>Hot chocolate</li><li>Cardamom flat white</li></ul>
PASS current is a symlink to releases/20261112-2 (releases/20261112-2)
PASS releases/20261112-2/public/menu-winter.html is intact
PASS config/app.conf matches the release's original (sha256 ceef5c28f70e...)
PASS bin/show-menu serves the winter menu
PASS shared/tmp is empty
PASS no files over 50 MiB; the tree uses 1 MiB
PASS old-releases.tar.gz contains releases 20261028 and 20261105 (and not 20261112-2)
PASS releases/ now holds only 20261112-2
RESULT: all checks passed
```

### Step 5: finish the incident note

For each of the four causes write: symptom, evidence (the command and what it showed), cause, fix (the exact command) and prevention (what would stop it happening again). Then answer: why did a single symptom ("old menu") have two independent causes, and in what order did you have to fix them to see progress?

## Validation

Your lab is complete when:

- [ ] `bin/show-menu` prints the **winter** menu with no fallback message.
- [ ] `bash check.sh` ends with `RESULT: all checks passed` (it exits 1 otherwise).
- [ ] Your incident note names all four causes, each with evidence, fix and prevention.

`check.sh` verifies: `current` is a symlink resolving to the existing `releases/20261112-2`; that release's winter menu is intact; its `config/app.conf` has the original checksum; the served menu is the winter one; `shared/tmp` is empty; no file over 50 MiB remains and the tree uses under 100 MiB; `archive/old-releases.tar.gz` (or `.tar.zst`) contains releases 20261028 and 20261105 but not 20261112-2; and `releases/` holds only 20261112-2.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Permission denied` on every change | `/srv/brewbase-web` belongs to root | Prefix the changing command with `sudo` |
| `mv current.new current` and the link is still wrong | Without `-T`, `mv` moved the new link *into* the directory `current` points to | `ls -l releases/*/current.new`, remove the stray link, use `mv -T` |
| `FAIL current is not a symbolic link` | `current` was replaced by a copied directory | `sudo rm -r current` (it is a copy, check first with `ls -ld`), then recreate the link |
| `FAIL ... is not the release's original configuration` | You copied the wrong backup, or edited it by hand | `diff` each candidate with what the release needs (its menu file must exist in `public/`) |
| `rm: invalid option -- 'r'` | You typed `rm -rf` as the file name without `--` | `sudo rm -- shared/tmp/-rf` |
| `du -sh *` shows almost nothing but `df` is high | `*` skips dot-directories | `sudo du -sh .[!.]*`; `sudo find . -size +100M` |
| `FAIL ... must contain releases/20261028/ ...` | Archive made with absolute paths or from the wrong directory | `cd /srv/brewbase-web` and run tar with `releases/...` paths; check with `tar -tzf` |
| You deleted a release by mistake | | Run `bash setup.sh` again: it rebuilds the broken starting point |

## Cleanup

```bash
cd ~/c02-labs/LAB05_Repair_A_Broken_Release_Directory
bash cleanup.sh
bash check.sh --cleaned
```

```text
removed /srv/brewbase-web
PASS /srv/brewbase-web removed
```

`cleanup.sh` deletes the tree only if it finds the `.c02-lab05` marker that `setup.sh` created. Keep your incident note for project P01.

## Stretch goals

- Run `bash setup.sh` again and fix everything in under 15 minutes without the README's questions.
- Write the atomic switch as a two-line habit you could paste into a runbook, and test a rollback to `20261105` before archiving it.
- Repeat with `tar --zstd` and compare the archive size and time with `time`.
- Find every dangling symlink on the whole server: `sudo find / -xtype l 2>/dev/null | head`.

## Incident note template

```text
Incident: BB-2214 site serves old menu        Date:            Author:
Symptom:
Timeline:  HH:MM  checked/changed  ->  saw
Cause 1 ... 4:  evidence | cause | fix (exact command) | prevention
What we will change so it does not happen again:
```
