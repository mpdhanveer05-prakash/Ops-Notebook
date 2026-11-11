# C01-LAB13 Why does the menu say "CafÃ©"?

> Lesson: [C01-L13 Data - formats, encodings and size](../../lessons/L13_Data_Formats_Encodings_And_Size.md) · Tier: `local-vm` · Cost: free · About 40 minutes · Broken start · Status: draft (not yet run on a VM or in CI)

## Objective

Write the same Brewbase menu excerpt as CSV, JSON and YAML. Then repair two files that break Linux tools:

- `menu_export.csv`: the 20-item menu exported by Brewbase's old Windows till. Accented names display as garbage and a simple count of available items returns 0.
- `specials.csv`: this week's specials, saved by an old spreadsheet program. On Linux all its rows merge into one line.

You finish with a clean `menu.csv` (UTF-8, LF line endings) that you will load into a database in C01-LAB14, and you can explain exactly why each file was broken.

## Environment and cost

Your Ubuntu 24.04 Desktop VM from C01-L05. Free. No internet access or `sudo` needed. Take a snapshot first if you like a safety net.

## Prerequisites

- Lesson C01-L13 sections 4.3 to 4.6 and the demonstration in section 7.
- You can open a terminal (Ctrl+Alt+T), use `cd` and `ls -l`, and save a file with Text Editor.

## Tools and versions

All preinstalled on Ubuntu 24.04 Desktop:

| Tool | Version on Ubuntu 24.04 | Used for |
|---|---|---|
| bash | 5.2 | Running the scripts |
| file | 5.45 | First guess at content type and encoding |
| hexdump (bsdextrautils) | from util-linux 2.39 | Showing the real bytes |
| iconv (glibc) | 2.39 | Testing and converting encodings |
| sed, tr, grep, wc, cat (GNU) | Ubuntu 24.04 defaults | Line endings and counting |
| python3 | 3.12 | Validating JSON and YAML (used by `check.sh`) |
| Text Editor (gnome-text-editor) | Ubuntu 24.04 default | Writing the excerpt files |

## What you will build

```text
~/c01-lab13/
├── excerpt.csv      you write: 3 menu items as CSV
├── excerpt.json     you write: the same 3 items as JSON
├── excerpt.yaml     you write: the same 3 items as YAML
├── menu_export.csv  provided, broken: Windows-1252 + CRLF   (keep it as the original)
├── menu.csv         you create: the export converted to UTF-8 + LF
└── specials.csv     provided, broken: CR-only line endings   (you fix it in place)
```

## Steps

### Step 0: get the lab files and run the setup

Copy this lab folder (`LAB13_Why_Does_The_Menu_Say_Cafe`, including `files/`) into your VM, for example by downloading the course repository inside the VM. Open a terminal in the lab folder and run:

```bash
bash setup.sh
```

```text
Lab files are ready in /home/learner/c01-lab13:
total 8
-rw-rw-r-- 1 learner learner 646 Nov 12 09:30 menu_export.csv
-rw-rw-r-- 1 learner learner  75 Nov 12 09:30 specials.csv
```

Your user name, dates and the `total` line will differ. Then move into the work folder:

```bash
cd ~/c01-lab13
```

**Why:** `setup.sh` creates `~/c01-lab13` and copies in the two faulty files. Running it again resets them (and deletes `menu.csv`), but never touches your `excerpt.*` files.

### Part A: one data set, three formats

1. Open Text Editor and create `~/c01-lab13/excerpt.csv` with exactly these four lines:

   ```text
   id,name,price_cents
   1,Espresso,240
   6,Café au lait,320
   8,Crème brûlée latte,420
   ```

   To type `é` on a US keyboard layout in Ubuntu, you can press Ctrl+Shift+U, type `e9`, then Space (for `è` use `e8`, for `û` use `fb`). Or copy the names from this page.

2. Create `excerpt.json` holding the same three items as a JSON **array of objects** with the keys `id`, `name` and `price_cents`. `id` and `price_cents` must be **numbers** (no quotes), `name` a string.
3. Create `excerpt.yaml` holding the same three items as a YAML **list**, each item with `id`, `name` and `price_cents`.
4. Check the JSON:

   ```bash
   python3 -m json.tool excerpt.json > /dev/null && echo "JSON OK"
   ```

   ```text
   JSON OK
   ```

   If you see `Expecting ',' delimiter: line 3 column ...` or similar, look at that line (or the one before it) for a missing comma, quote or bracket.

**Why:** you see the same data three ways and feel the differences: CSV has no types, JSON needs quotes and commas everywhere, YAML depends on indentation. Lesson section 4.3 shows reference versions if you get stuck.

### Part B: the menu export from the old till

**The symptom.** The website team says: "When we load the till's menu export, accented names come out wrong, and our availability count says nothing is available."

1. Look at an accented item and count the available items:

   ```bash
   grep 'au lait' menu_export.csv
   grep -c ',yes$' menu_export.csv
   ```

   ```text
   6,Caf� au lait,coffee,320,yes
   0
   ```

   Two separate problems: the `é` is shown as `�`, and a line that visibly ends in `,yes` does not match `,yes$` (`$` means "end of line").

2. Ask `file` for a first guess:

   ```bash
   file menu_export.csv
   ```

   ```text
   menu_export.csv: CSV ISO-8859 text
   ```

   "ISO-8859" means a single-byte legacy code page, not UTF-8. (This is the wording of a newer `file` release; `file` 5.45 on Ubuntu 24.04 may word it differently, may say `CSV text`, and may or may not mention CRLF. Treat it as a hint.)

3. Look at the actual bytes of that line:

   ```bash
   grep 'au lait' menu_export.csv | hexdump -C
   ```

   ```text
   00000000  36 2c 43 61 66 e9 20 61  75 20 6c 61 69 74 2c 63  |6,Caf. au lait,c|
   00000010  6f 66 66 65 65 2c 33 32  30 2c 79 65 73 0d 0a     |offee,320,yes..|
   0000001f
   ```

   Two pieces of evidence: `é` is the single byte `e9` (Windows-1252/Latin-1; in UTF-8 it would be `c3 a9`), and the line ends `0d 0a` (CRLF; a Linux file ends with `0a` only).

4. Confirm the line endings in a more readable way and prove the encoding is not UTF-8:

   ```bash
   head -n 3 menu_export.csv | cat -A
   iconv -f UTF-8 -t UTF-8 menu_export.csv > /dev/null
   ```

   ```text
   item_id,name,category,price_cents,available^M$
   1,Espresso,coffee,240,yes^M$
   2,Double espresso,coffee,300,yes^M$
   iconv: illegal input sequence at position 197
   ```

   `^M` is the CR byte. Position 197 is the byte offset (counted from 0) of the first `é`. Python fails at the same place if you try to read the file as UTF-8:

   ```bash
   python3 -c "open('menu_export.csv', encoding='utf-8').read()"
   ```

   The last line of the error is:

   ```text
   UnicodeDecodeError: 'utf-8' codec can't decode byte 0xe9 in position 197: invalid continuation byte
   ```

5. **Fix both problems in one pipeline** and write the result to a *new* file, `menu.csv`:

   ```bash
   iconv -f WINDOWS-1252 -t UTF-8 menu_export.csv | sed 's/\r$//' > menu.csv
   ```

   No output means success. `iconv` decodes the bytes as Windows-1252 (what the till really wrote) and re-encodes them as UTF-8; `sed` removes the CR before each line end. Never redirect into the file you are reading (`> menu_export.csv`): the shell would empty it first.

6. Verify:

   ```bash
   ls -l menu.csv
   grep 'au lait' menu.csv
   grep -c ',yes$' menu.csv
   wc -l menu.csv
   iconv -f UTF-8 -t UTF-8 menu.csv > /dev/null && echo "valid UTF-8"
   ```

   ```text
   -rw-rw-r-- 1 learner learner 632 Nov 12 09:41 menu.csv
   6,Café au lait,coffee,320,yes
   17
   21 menu.csv
   valid UTF-8
   ```

   The file shrank by 14 bytes: 21 CR bytes removed (one per line) and 7 bytes added, because the 7 accented letters now take two bytes each instead of one. 21 lines are the header plus 20 items, of which 17 are available.

### Part C: the specials that merge into one line

**The symptom.** "The specials file has three rows in the spreadsheet, but on the server `wc -l` says it has none."

1. Investigate:

   ```bash
   wc -l specials.csv
   file specials.csv
   cat -A specials.csv; echo
   ```

   ```text
   0 specials.csv
   specials.csv: ASCII text, with CR line terminators
   day,item_id,special_price_cents^MMonday,4,300^MWednesday,8,380^MFriday,10,320^M
   ```

   There is no `$` anywhere: the file contains no LF bytes at all, only CR (`^M`) between the rows. To Linux tools the whole file is one line. (`; echo` just moves your prompt to a new line, because the file does not end with LF.) Try `cat specials.csv; echo` without `-A` too: each row overwrites the previous one on screen and you see a jumble.

2. Fix it by translating every CR into LF:

   ```bash
   tr '\r' '\n' < specials.csv > specials.tmp && mv specials.tmp specials.csv
   ```

3. Verify:

   ```bash
   wc -l specials.csv
   cat specials.csv
   ```

   ```text
   4 specials.csv
   day,item_id,special_price_cents
   Monday,4,300
   Wednesday,8,380
   Friday,10,320
   ```

**Why `tr` and not `sed` here?** `sed` works line by line, and this file has no line ends for it to find. `tr` works byte by byte, so it can replace every CR wherever it is.

### Part D: make the "CafÃ©" on purpose

Now reproduce the website's original problem: read your *correct* UTF-8 file as if it were Windows-1252.

```bash
iconv -f WINDOWS-1252 -t UTF-8 menu.csv | grep 'au lait'
```

```text
6,CafÃ© au lait,coffee,320,yes
```

This is exactly what the website showed. In your notes, write two or three sentences explaining, byte by byte, why `é` (`c3 a9`) becomes `Ã©`, and why the till file in Part B showed `�` instead. Do **not** save this output: it is the mistake, not a fix.

## Validation

From the lab folder (where `check.sh` is), run:

```bash
bash check.sh
```

On success every line starts with `PASS` and the script ends with:

```text
All checks passed.
```

It checks that:

- `excerpt.csv`, `excerpt.json` and `excerpt.yaml` exist, are valid UTF-8 with LF endings, contain the three item names spelled exactly, and parse correctly (JSON: three objects with number values for `id` and `price_cents`; YAML: three items, parsed with Python's YAML library if installed, otherwise a structure check).
- `menu.csv` is valid UTF-8, has no CR bytes, has 21 lines with 5 fields each and an intact header, spells all five accented names correctly, contains no `Ã` (a sign of double conversion) and has 17 lines ending in `,yes`.
- `specials.csv` has no CR bytes, 4 lines, and the header on its own line.

The exit code is 0 only if every check passes (`echo $?` after running it). Straight after `setup.sh`, the check fails: that proves the faults are real.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `menu.csv` is empty | You redirected into the file you were reading, or the first command in the pipeline failed | Re-run the Part B step 5 pipeline exactly as shown, writing to `menu.csv` |
| `check.sh` reports `Ã` in `menu.csv` | You converted a file that was already UTF-8 (for example ran the conversion on `menu.csv` itself) | Re-run step 5 from `menu_export.csv`; if you changed that file, run `setup.sh` again first |
| `iconv: conversion from ... unsupported` | Misspelt encoding name | Use `WINDOWS-1252` (or `CP1252`); `iconv -l` lists the names |
| `grep -c ',yes$' menu.csv` still prints 0 | The `sed` part was missed, so CRs remain | `sed -i 's/\r$//' menu.csv` |
| `wc -l specials.csv` still prints 0 | `sed` was used instead of `tr` | Use the `tr` command from Part C |
| JSON check fails on numbers | `"240"` in quotes is a string | Remove the quotes around `id` and `price_cents` values |
| YAML check fails | Tabs used for indentation, or the keys not indented under `- ` | Indent with two spaces so `name:` lines up under `id:` |
| Accented letters in your excerpt files are `?` | Characters typed through a keyboard method that did not insert them | Copy the names from this page, or use Ctrl+Shift+U then the hex code |
| `bash: check.sh: No such file or directory` | You are in `~/c01-lab13`, not the lab folder | `cd` back to the lab folder; `check.sh` finds `~/c01-lab13` by itself |

## Cleanup

From the lab folder:

```bash
bash cleanup.sh
bash check.sh --cleaned
```

```text
Removed /home/learner/c01-lab13
PASS /home/learner/c01-lab13 has been removed
```

Keep a copy of `menu.csv` first if you want to use your own version in C01-LAB14 (the next lab also provides a clean copy). Also remove the demo folder from the lesson if you created it: `rm -r ~/c01-l13-demo`.

## Stretch goals

- Write `excerpt.xml` with the same three items and check it with `python3 -c "import xml.etree.ElementTree as ET; ET.parse('excerpt.xml'); print('XML OK')"`.
- Run `wc -c excerpt.*` and explain why the JSON and YAML files are bigger than the CSV for the same data.
- Simulate double encoding: `iconv -f WINDOWS-1252 -t UTF-8 menu.csv > double.csv`, look at the `au lait` line with `hexdump -C`, then repair it with `iconv -f UTF-8 -t WINDOWS-1252 double.csv > repaired.csv` and prove `repaired.csv` is identical to `menu.csv` with `cmp menu.csv repaired.csv` (no output means identical).
- Run `gzip -k menu.csv` and calculate the compression ratio. Why is it much lower than for the 10,000-line log in the lesson?
