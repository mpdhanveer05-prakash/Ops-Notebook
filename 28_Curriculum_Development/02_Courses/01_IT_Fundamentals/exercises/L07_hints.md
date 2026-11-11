# C01-L07 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: creating a tree in one go</summary>

`mkdir` creates directories. With `-p` it also creates any missing parent directories and does not complain if a directory already exists, so `mkdir -p ~/brewbase-share/menu/archive` creates both `brewbase-share`, `menu` and `archive`. You can list several paths after one `mkdir -p`. You can also use the Files app (right-click → New Folder).
</details>

<details><summary>Hint 2: creating small files</summary>

`echo "some text" > menu/drinks.csv` creates a file containing that line (and replaces it if it exists). A name with spaces must be quoted: `echo "hi" > "docs/How to upload.txt"`. To rename or move, use `mv old-name new-name` (also quoted if there are spaces).
</details>

<details><summary>Hint 3: the photo</summary>

`cp source destination` copies. The lab's photo is at `~/c01-lab07/shop/photos/latte.txt` (or `latte.jpg` if you rebuilt the lab). Give the copy a `.jpg` name, then run `file` on it to prove the content is a JPEG.
</details>

<details><summary>Hint 4: working out a relative path</summary>

`cd` into the starting directory and count how many levels you must go **up** before you reach a directory that contains the target: write `..` once for each. Then write the names going **down**. Test it: `ls` followed by your path must list the file. A hidden file still needs its leading dot in the path.
</details>

<details><summary>Hint 5: the filesystem facts</summary>

`df -hT ~/brewbase-share` prints the type and free space of the filesystem that holds that directory, whichever disk it is on. You can paste a command's output into a file with `>>`: `df -hT ~/brewbase-share >> docs/LAYOUT.txt` appends instead of replacing.
</details>

<details><summary>Hint 6: naming rules</summary>

Think about the problems in section 4.2 (case sensitivity, characters Windows forbids) and section 4.4 (extensions that match content), and about typing names with spaces in a terminal.
</details>
