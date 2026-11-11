# C01-L07 Knowledge check: answers

1. **b) `../photos/latte.jpg`.** `..` goes up from `menu` to `shop`, then down into `photos`. (a) and (d) look for a `photos` directory *inside* `menu`; (c) is an absolute path to a `/photos` directory at the root of the tree.

2. **c) `C:\Users\learner\notes.txt`.** It starts from a drive's root. The others start from the current directory: (a) has no drive letter or leading separator, (b) begins with `..`, (d) with `.`.

3. **c) FAT32.** FAT32 stores file sizes in 32 bits, so no single file can reach 4 GiB (4,294,967,295 bytes is the maximum); free space does not matter. NTFS and exFAT have no practical limit at this size, and ext4's limit is 16 TiB.

4. **Model answer.** Windows gives each volume its own drive letter and its own separate tree, whose root is written like `C:\`; a USB stick becomes another tree such as `E:\`. Linux has a single tree whose root is `/`; every other filesystem (a second partition, a USB stick, a network share) is attached (mounted) at a directory in that tree, its mount point, such as `/media/learner/USBSTICK`. So a Linux path never contains a drive letter, and which disk a file is on depends on which mount point the path passes through.

5. **Partitioning** writes a partition table that divides the disk into slices (partitions). **Formatting** writes an empty filesystem (NTFS, ext4, exFAT...) into a partition, creating the structures for directories, names, metadata and free-space tracking. **Mounting** attaches the formatted volume to the OS so programs can use it: at a mount point directory on Linux and macOS, or as a drive letter on Windows. Order: partition, then format, then mount.

6. **Linux (or macOS):** run `file invoice.pdf`; it reads the content and reports the real type (for example "ASCII text" or "Zip archive data"). **Any OS:** look at the first bytes, either with section 7.4's Python script or by opening the file in a hex viewer, and compare them with known magic numbers: a real PDF starts with `%PDF-` (`25 50 44 46 2D`). Also acceptable: opening it in a plain-text editor to see whether it is readable text (without saving it).

7. **Regular file** (first character `-`); owner **`learner`**, group **`brewbase`**; size **1,840 bytes**; only the **owner** may write (`rw-`); members of `brewbase` may read (`r--`); everyone else has no access (`---`). It was last modified on 12 November at 09:12.

8. **Cause:** `config/settings.json` is a relative path, resolved from the process's current working directory. The developer runs the script from the project directory, where `config/` exists; the scheduler starts it from a different directory (often `/` or the service account's home), where it does not. **Fixes (any two):** use the absolute path (for example `/srv/brewbase/config/settings.json`); build the path from the script's own location (in Python, from `__file__`); configure the scheduler to start the script in the project directory; pass the configuration path as a setting or command-line argument.

9. **Hiding is not protection.** A leading dot only keeps the file out of default listings; anyone who can read the directory sees it with `ls -a`, and anyone with read permission can open it. The file must be protected by **permissions**: owned by the account that needs it, readable only by that owner (for example `-rw-------`), and kept out of shared folders and version control. Better still, keep secrets in a dedicated secret store (C21 covers this).
