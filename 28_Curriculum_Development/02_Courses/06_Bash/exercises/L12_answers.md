# C06-L12 Knowledge check: answers

1. **The names of accounts with a UID of 1000 or more.** `-F:` splits `/etc/passwd` at colons; field 3 is the UID, field 1 the user name. On Ubuntu and Rocky that is the human accounts plus `nobody` (UID 65534) - add `&& $3 < 65534` to exclude it.

2. `NR` counts records read so far across **all** input files; `FNR` restarts at 1 at the start of **each** file. While awk reads the first file, both counters move together, so `NR == FNR`; from the first record of the second file on, `NR` is larger. (If the first file is empty, the test is true for the second file too - a known edge case.)

3. `awk '{ s += $NF; n++ } END { if (n) printf "%.3f\n", s / n; else print "no data" }' access.log` - on the LAB10 log it prints `0.097`; on an empty file `no data`. `$NF` is the request time even though the user agent contains spaces.

4. **The shell value becomes part of the awk program.** A value with quotes, spaces or awk syntax breaks the program, and a crafted value can add statements (for example a `system()` call) - code injection. Safe: `awk -v limit="$limit" '$3 > limit' file`.

5. **On Ubuntu `awk` is mawk, which does not have the gawk extension `asort`;** on Rocky `awk` is gawk. Fixes: (1) remove the dependency - print unsorted from awk and pipe to `sort`; or (2) call `gawk` explicitly (shebang `#!/usr/bin/gawk -f` or `gawk '...'`) and install the `gawk` package as a documented dependency.

6. ```text
   x 8
   y 7
   ```
   The array sums values per key (5 + 3 for `x`); `sort` fixes the order.

7. **The files are in the wrong order.** `NR == FNR` is true for the *first* file, so the program builds `p` from `orders.csv` (wrong keys and values) and then looks up `prices.csv` lines in it. Put the lookup file first: `... prices.csv orders.csv`, and look up the right field of the order (`p[$2]` for the item column).

8. **The default field separator is whitespace,** and a CSV line usually has no spaces, so the whole line is field 1. Use `-F,` (and remember that quoted fields containing commas still break, section 4.1).
