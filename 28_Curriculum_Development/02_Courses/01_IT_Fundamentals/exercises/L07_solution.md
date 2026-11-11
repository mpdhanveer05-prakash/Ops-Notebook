# C01-L07 Practical assignment: reference solution

Open only after you have a complete answer of your own. Commands are for the Ubuntu 24.04 VM. Steps 1-4 and the two relative paths were tested with Git Bash on Windows (the same commands as Ubuntu); the `df` line and the final `ls` output below are illustrative.

**Steps 1-4: commands**

```bash
# Ubuntu 24.04 VM
mkdir -p ~/brewbase-share/menu/archive ~/brewbase-share/photos ~/brewbase-share/orders/2026-11 ~/brewbase-share/docs
cd ~/brewbase-share
echo "item,price" > menu/drinks.csv
echo "item,price" > menu/pastries.csv
echo "item,price" > menu/archive/menu-2026-10.csv
echo "order_id,item,qty" > orders/2026-11/orders-2026-11-12.csv
echo "Upload before 18:00" > "docs/How to upload.txt"
mv "docs/How to upload.txt" docs/how-to-upload.txt
cp ~/c01-lab07/shop/photos/latte.txt photos/latte.jpg
echo "Use lower-case names with no spaces." > .upload-rules
```

**Step 5: `docs/LAYOUT.txt` (example)**

```text
(a) Absolute path of the share: /home/learner/brewbase-share
(b) From orders/2026-11 to menu/drinks.csv: ../../menu/drinks.csv
(c) From menu/archive to .upload-rules: ../../.upload-rules
(d) file photos/latte.jpg: photos/latte.jpg: JPEG image data, JFIF standard 1.01, ... 16x16, components 3
(e) Filesystem: ext4, 12G available (df -hT ~/brewbase-share)
(f) Naming rules:
    1. Lower-case names only. Linux is case-sensitive and Windows is not, so "Drinks.csv" and
       "drinks.csv" are two files on the server but the same file on a shop laptop.
    2. No spaces or Windows-forbidden characters (\ / : * ? " < > |); use - or _ instead.
       Spaces must be quoted in every command and break careless scripts; forbidden
       characters make a file impossible to open on Windows.
    (Also acceptable: "the extension must match the content", "dates as YYYY-MM-DD so
     names sort in date order".)
```

**Proof the relative paths work** (output from the test run):

```bash
cd ~/brewbase-share/orders/2026-11 && ls ../../menu/drinks.csv
cd ~/brewbase-share/menu/archive && ls -a ../../.upload-rules
```

```text
../../menu/drinks.csv
../../.upload-rules
```

**Final tree** (`ls -aR ~/brewbase-share`, shortened): `.upload-rules`, `docs/` (`how-to-upload.txt`, `LAYOUT.txt`), `menu/` (`archive/menu-2026-10.csv`, `drinks.csv`, `pastries.csv`), `orders/2026-11/orders-2026-11-12.csv`, `photos/latte.jpg`.

**Marking notes**
- The relative paths are marked by testing them, not by comparing text: `../../menu/./drinks.csv` is also correct.
- Accept `~/brewbase-share` for (a) only if the learner also gives the expanded `/home/<user>/brewbase-share`; `~` is a shell shortcut, not part of the path.
- Free space must match `df -hT` at marking time within a gigabyte or two; the filesystem type is `ext4` on a default Ubuntu install.
- A photo named `latte.jpeg` is fine; `latte.txt` is not (the extension must match the content).
- Common error: `How to upload.txt` left with spaces, or renamed without quotes so `mv` fails with "target 'upload.txt' is not a directory".
