# C01-L09 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: placing each message in the chain</summary>

Use the table in lesson section 5. Look for the key words: "error while loading shared libraries", "command not found", "203/EXEC" with "Permission denied", a relative file name, "Address already in use". Each matches one row.
</details>

<details><summary>Hint 2: item 1 (a library)</summary>

Which command lists a program's shared libraries and marks the missing ones? Libraries are normally installed by the package manager, often as a dependency of the program itself.
</details>

<details><summary>Hint 3: item 2 (exit code 127)</summary>

The script is fine; the shell could not find a program called `node` in any `PATH` folder. Is Node.js installed at all? `command -v node` answers that.
</details>

<details><summary>Hint 4: item 3 (systemd and permissions)</summary>

systemd tried to execute the file named in `ExecStart=` directly. What must be true of a file for the kernel to execute it? Look at it with `ls -l`. Remember the "no 777" rule.
</details>

<details><summary>Hint 5: item 4 (only fails at boot)</summary>

What is different between "the manager runs it from its folder" and "systemd starts it at boot"? Think about the working directory a system service gets by default, and about how the path `prices.csv` is resolved.
</details>

<details><summary>Hint 6: item 5 (port)</summary>

Two programs cannot listen on the same address and port. Which command shows who is listening already?
</details>
