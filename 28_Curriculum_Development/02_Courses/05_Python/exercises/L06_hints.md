# C05-L06 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: collecting the files</summary>

`files = [p for p in root.rglob("*") if p.is_file()]` lists every regular file (the `is_file()` filter drops directories). Call `p.stat()` once per file and keep the result in a dictionary, `stats = {p: p.stat() for p in files}`; both `st_size` and `st_mtime` come from the same object.
</details>

<details><summary>Hint 2: per-directory totals</summary>

`p.relative_to(root).parts` is a tuple such as `("web", "access-20261111.log")`. If it has more than one element, the first is the top-level directory; if it has one, the file is directly in `root` and belongs to `"."`. Add the size into a dictionary with `totals[name] = totals.get(name, 0) + size`, or use `defaultdict(int)`.
</details>

<details><summary>Hint 3: human-readable sizes</summary>

Divide by 1024 repeatedly: loop over `("B", "KiB", "MiB", "GiB")`, and stop when the value is below 1024. Bytes print without decimals; the other units use one decimal (`f"{size:.1f} {unit}"`). Check: 60,300 bytes is 58.9 KiB.
</details>

<details><summary>Hint 4: the three largest and the old files</summary>

`sorted(files, key=lambda p: (-stats[p].st_size, p.name))[:3]` handles ties by name. Old files: `st_mtime < time.time() - days * 86400`. Use `relative_to(root).as_posix()` for the names in the report so it looks the same on Windows.
</details>

<details><summary>Hint 5: the atomic write</summary>

`fd, tmp = tempfile.mkstemp(dir=output.parent, prefix=".tmp-")`, then `with os.fdopen(fd, "w", encoding="utf-8") as f: f.write(text)`, then `os.replace(tmp, output)`. Wrap it in `try`/`except BaseException:` that calls `Path(tmp).unlink(missing_ok=True)` and re-raises. Create the JSON text (`json.dumps(report, indent=2)`) before opening the temporary file, so a serialisation error never leaves anything behind.
</details>

<details><summary>Hint 6: testing the failure path</summary>

Call your write function with a value that is not a string (`write_atomic(path, object())`) and check that the original file is unchanged and that `list(dir.glob(".tmp-*"))` is empty. `Path.glob` matches names that start with a dot, unlike the shell.
</details>
