# C05-L06 Knowledge check: answers

1. Without an encoding, Python uses the system's default, which differs between machines (UTF-8 on current Linux, often a legacy code page on Windows), so the same script can read or write different characters, or crash, depending on where it runs. `errors="replace"` makes undecodable bytes become the replacement character `�` instead of raising `UnicodeDecodeError`, so one bad byte does not stop a whole log run. It is a bad idea when silent corruption matters: configuration, data that you will write back, or any file where a wrong character is worse than a failure. (Objective 1.)

2. `glob("*.log")` matches only inside directory `a`; `rglob("*.log")` searches `a` and all directories below it. `a/b/c.log` is matched only by `rglob` (`glob("*/*.log")` or `glob("**/*.log")` would also match it).

3. Iterating a file object reads it in chunks behind the scenes and yields one line at a time, so memory use is roughly the buffer plus one line, whatever the file size. `readlines()` builds a list of every line in memory first, so memory use grows with the file: 20 GB of text needs more than 20 GB of RAM. (Objective 2.)

4. Mode `"w"` truncates the file to zero bytes when it is opened, before any data is written; a crash leaves it empty or partly written, and a reader may see that state. Safe replacement: (1) create a temporary file in the same directory as the target; (2) write all the data to it, flush and optionally `fsync`; (3) `os.replace(tmp, target)`; (4) on any error delete the temporary file and re-raise, leaving the original untouched. (Objective 4.)

5. A rename is atomic only within one file system; across file systems it degrades into copy-then-delete during which a reader can see a partial file, and `os.replace(tmp, target)` fails with "Invalid cross-device link" if the directories are on different file systems. The same directory guarantees the same file system. `os.replace` overwrites an existing target on every platform; `os.rename` raises an error on Windows when the target exists.

6. `path.stat().st_mtime < time.time() - 7 * 86400`. (86,400 is the number of seconds in a day.)

7. `copy2` also copies metadata, notably the modification time (and permission bits), while `copy` gives the new file the current time. If a cleanup judges age by `st_mtime`, a plain copy looks brand new and is never cleaned up (or an archive step restarts the clock on old data).

8. On Windows, a file that another process has open cannot be deleted or renamed, so `PermissionError` appears; Linux allows it. Fix: make sure the other program (or your own script) closed the file with `with`, retry later, or schedule rotation when the file is not in use. The `\r\n` endings come from text mode: on Windows, writing `\n` produces `\r\n`. Fix: `open(path, "w", encoding="utf-8", newline="\n")` for files meant for Linux. (Objective 3 context.)

9. Run the script twice and compare the state: take a snapshot (a mapping of each path to size, modification time and hash, as `verify_archive.py` does) after the first run, run again, and assert that the second snapshot is identical and that the second run printed no "compress" or "delete" actions. For example `snap1 = snapshot(dir)`; `run()`; `assert snapshot(dir) == snap1`.

10. A `/` operator segment that starts with `/` replaces everything before it, so `Path("/var/log") / "/etc/passwd"` is `/etc/passwd`, and `..` segments can climb out of the directory. Guard by resolving and checking containment: `p = (base / name).resolve()`; `if base.resolve() not in p.parents: raise ValueError`, or accept only names that match a strict pattern with no separators (for example `name == Path(name).name`).
