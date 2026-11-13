# C05-L02 Practical assignment: hints

Open one hint at a time. If you have no Linux machine at hand, save this sample as `df.txt` (it is the output of `df -P -B1` on a Brewbase server):

```text
Filesystem                         1-blocks        Used   Available Capacity Mounted on
tmpfs                             408576000     1503232   407072768       1% /run
/dev/mapper/ubuntu--vg-ubuntu--lv 31526391808 27087260160  2806240768      91% /
tmpfs                            2042880000           0  2042880000       0% /dev/shm
/dev/sda2                         2040373248   198451200  1720610816      11% /boot
/dev/sdb1                         53660876800 44870967296  8789909504      84% /var/lib/brewbase
```

<details><summary>Hint 1: reading the lines and skipping the header</summary>

`lines = open(path, encoding="utf-8").read().splitlines()` gives a list of lines without newline characters. `lines[1:]` is every line except the first (a slice, section 4.5). Loops are formally introduced in C05-L03; for now `for line in lines[1:]:` followed by an indented block runs the block once per line.
</details>

<details><summary>Hint 2: which field is which</summary>

`line.split()` gives six fields: filesystem, size, used, available, capacity, mount. Indexes 1, 2 and 5 are the ones you need. Convert sizes with `int()`.
</details>

<details><summary>Hint 3: the formatting</summary>

`f"{mount:<20} {used / GIB:6.1f}/{size / GIB:<6.1f} GiB {pct:5.1f}%"` where `GIB = 1024 ** 3`. Build the warning suffix first: `mark = "  <-- WARN" if pct >= warn else ""`.
</details>

<details><summary>Hint 4: why your percentage differs from df's Capacity column</summary>

`df` computes `used / (used + available)` and rounds up. Filesystems reserve space for root (5 % on ext4 by default), so `used + available` is smaller than `size`. The assignment asks for `used / size`; both are legitimate, but say which one a report uses.
</details>
