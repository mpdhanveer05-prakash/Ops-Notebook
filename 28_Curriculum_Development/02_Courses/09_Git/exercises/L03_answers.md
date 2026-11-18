# C09-L03 Knowledge check: answers

1. **c) blob.** A blob stores the raw bytes of a single file's content. It contains no filename, permissions or timestamp — only the bytes. The filename and permissions are stored in the tree object that references the blob.

2. **b) One — both tree entries reference the same SHA.** Git computes the SHA-1 from the file bytes. Identical content produces an identical hash. Both directory entries point to the same blob object in `.git/objects/`.

3. **c) The grandparent of HEAD, following the first parent at each merge.** The `~` operator follows the first-parent chain. `HEAD~2` = first parent of (first parent of HEAD). `HEAD^2` would select the second parent of a merge commit, not `HEAD~2`.

4. **c) The full 40-character SHA-1 of commit abc1234.** In detached HEAD state `.git/HEAD` contains the raw 40-hex-character SHA-1 of the commit, not a symbolic ref. The short ID `abc1234` (option b) is never stored; "nothing" (d) is wrong because HEAD always contains a value.

5. **c) `git write-tree`.** `write-tree` reads the current index and writes a tree object to the object store, returning its SHA-1. `update-index` (a) adds files to the index. `hash-object` (b) creates blob objects. `update-ref` (d) moves a ref pointer to a given SHA-1.

6. **b) The SHA-1 of the commit at the tip of main.** The file `.git/refs/heads/main` contains a single line with the 40-character SHA-1 of the most recent commit on that branch. It is not a list (a), not HEAD (c), and not a diff (d).

7. **a) A compressed bundle of multiple Git objects, created by `git gc` or during `git fetch`.** Packfiles store many objects together in a delta-compressed format for efficiency. A ZIP archive (b), the index binary (c), and the push payload (d) are all different things.

8. **c) Has two or more parent commit SHAs.** A merge commit records every branch tip that was merged, so it has at least two parent SHA-1 values. It still has a full tree object (a is wrong), the tree differs from both parents (b is wrong), and there is no special flag in the object header (d is wrong).
