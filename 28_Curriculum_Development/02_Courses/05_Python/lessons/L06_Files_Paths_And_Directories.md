---
id: C05-L06
course: C05
module: C05-M2
title: Files, paths and directories
level: beginner
type: hands-on
estimated_minutes: 120
prerequisites: [C05-L05]
environment: local
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS, or WSL2 Ubuntu 24.04", "CPython 3.12 or newer (examples recorded with 3.13)", "In-browser Python on the course website (virtual filesystem)"]
diagrams: []
labs: [C05-LAB06]
browser: {runtime: python, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Files, paths and directories

## 1. Lesson introduction

Operations work is full of files: log files that grow until the disk fills, configuration files that must be replaced without breaking the service that reads them, backups to count and age, archives to create, temporary files to clean up. In Bash you used `ls`, `find`, `cp`, `gzip` and redirection. In Python the same jobs are done by a handful of standard-library modules, and the result is code that is easier to test, handles odd file names safely, and runs on Windows as well as Linux.

Files are also where scripts hurt people. A script that reads a 20 GB log into memory takes the server down. A script that writes a configuration file in place can be interrupted halfway and leave a half-written file that the service then loads. A script that opens a file without naming its encoding works on your laptop and crashes on the server when a log line contains a stray byte. A cleanup script that deletes "everything older than 7 days" and is run twice can delete things it should have archived. This lesson is about doing file work in ways that survive those problems.

**The problem this lesson solves:** you will read and write text files safely with context managers and explicit encodings, process large logs one line at a time, find, copy, move, compress and delete files with `pathlib`, `shutil`, `gzip` and glob patterns, decide a file's age from its modification time, write files **atomically** so readers never see a half-written file, and know what changes between Linux, Windows and WSL2. The lab is a log archiver that must give the same result when you run it twice.

## 2. Prerequisites

- Functions and modules (C05-L05); dates with `datetime` (C05-L05, section 4.8); lists, dicts and comprehensions (C05-L04).
- File system basics: paths, permissions, owners, links (C02-L04, C02-L07), and compression with `gzip` and `tar` on the command line (C02-L07).
- Python 3.12 or newer. The lab runs on Linux or WSL2 because it uses file timestamps; the lesson examples also run on Windows and in the browser.

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Read and write text files safely with context managers and explicit encodings.
2. Process large log files line by line without loading them into memory.
3. Find, copy, move, compress and delete files with `pathlib`, `shutil` and glob patterns.
4. Write files atomically so readers never see a half-written file.

## 4. Conceptual explanation

### 4.1 Paths as objects: `pathlib`

A path is text such as `/var/log/orders-api/app.log`, but treating it as a plain string leads to bugs: forgetting the separator, doubling it, using `/` on one OS and `\` on another. `pathlib.Path` wraps a path in an **object** that knows the rules of the operating system.

- **Joining** uses the `/` operator, whatever the OS: `Path("logs") / "orders-api" / "app.log"` is `logs/orders-api/app.log` on Linux and `logs\orders-api\app.log` on Windows. A segment that is itself absolute replaces everything before it: `Path("/var/log") / "/etc/passwd"` is `/etc/passwd`, so never join untrusted input without checking it.
- **Parts of a path:** `.name` (`app.log`), `.stem` (`app`), `.suffix` (`.log`), `.parent` (the directory), `.parts` (a tuple of components), `.with_suffix(".gz")`, `.with_name("x")`.
- **Questions about the file system:** `.exists()`, `.is_file()`, `.is_dir()`, `.resolve()` (make absolute and follow symbolic links), `.stat()` (size, times, mode).
- **Listing:** `.iterdir()` yields the entries of one directory; `.glob("*.log")` yields matches in one directory; `.rglob("*.log")` searches the whole tree below. Results come in no guaranteed order, so wrap them in `sorted(...)` when order matters.
- **Changing things:** `.mkdir(parents=True, exist_ok=True)` creates a directory (and its parents) without complaining if it already exists; `.unlink(missing_ok=True)` deletes a file; `.rename(target)` renames; `.rmdir()` removes an empty directory; `.read_text(encoding=...)`, `.write_text(text, encoding=...)`, `.read_bytes()`, `.write_bytes(data)` handle small files in one call.

**Glob patterns** are the shell's wildcards: `*` any characters within one name, `?` one character, `[abc]` one of a set, `**` in `rglob` any depth. `logs.glob("*.log")` matches `app.log` but not `app.log.1`; `rglob("app.log*")` matches both.

You will still see the older `os.path` functions (`os.path.join`, `os.path.exists`, `os.listdir`) in existing scripts. They work and are fine to read; for new code prefer `pathlib`.

### 4.2 Opening files: modes, encodings and context managers

`open(path, mode, encoding=...)` returns a **file object**. The main modes: `"r"` read text (the default), `"w"` write text and **truncate** (empty) the file first, `"a"` append at the end, `"x"` create and fail with `FileExistsError` if it already exists, and the same letters with `b` (`"rb"`, `"wb"`) for **bytes**, with no text decoding. The mode `"w"` destroys existing content the moment the file is opened, which is why section 4.7 exists.

Always use `open` inside a **context manager**, the `with` statement:

```python
with open(path, encoding="utf-8") as f:
    text = f.read()
```

`with` guarantees that the file is closed when the block ends, even if an exception occurs. Closing flushes buffered data to the operating system and releases the file handle. A script that forgets to close files leaks handles (Linux allows 1,024 open files per process by default, which long-running scripts can exhaust), and on Windows an open file cannot be deleted. The explicit `f.close()` pattern is easy to get wrong; `with` is the idiom.

**Encoding.** A file contains bytes; text is those bytes decoded with an **encoding**. Most modern systems use **UTF-8**, but Python's default encoding for `open` depends on the system's locale (UTF-8 on current Linux, often a legacy code page such as cp1252 on Windows). A script that does not name the encoding can therefore behave differently on two machines. The rule: **always pass `encoding="utf-8"`** for text files (or whatever encoding the file really has). Newer Python versions are moving to UTF-8 as the default (PEP 686 targets Python 3.15), but scripts must run on the versions you have today, and being explicit costs nothing.

**Bad bytes.** Logs often contain bytes that are not valid UTF-8: a binary probe sent to a web port, a truncated multibyte character, a log written in a legacy encoding. By default Python raises `UnicodeDecodeError` and the whole script stops. For log processing, pass `errors="replace"`: invalid bytes become the replacement character `�` (shown as a diamond with a question mark) and processing continues. Use it for logs; do not use it for files where silent data corruption would matter, such as configuration or data you will write back.

**Newlines.** In text mode Python translates line endings: reading turns `\r\n` and `\n` both into `\n`; writing turns `\n` into the platform's line ending, which is `\r\n` on Windows. A file you write on Windows therefore has Windows line endings unless you pass `newline="\n"` to `open`. Use that when a file is for Linux (a shell script with `\r` characters fails with `bad interpreter` errors; C02 and C06 cover why).

### 4.3 Reading line by line and reading the tail

A file object is **iterable**: `for line in f:` yields one line at a time (including the trailing `\n`) and reads the file in chunks behind the scenes, so memory use stays small whatever the file size. This is the way to process logs: it works on a 20 GB file with the same few megabytes of memory as a 20 KB one. By contrast `f.read()`, `f.readlines()` and `path.read_text()` load **everything** into memory; they are fine for small configuration files and wrong for logs.

Typical line-processing code strips the newline, skips blanks and comments, and counts what it sees. `enumerate(f, start=1)` gives line numbers for error messages.

**Reading the end of a big file** (like `tail`) must not read the beginning. Open in binary mode, jump near the end with `f.seek(offset, whence)` and read from there. `whence=2` (`os.SEEK_END`) counts from the end: `f.seek(-4096, 2)` goes 4,096 bytes before the end (it fails if the file is smaller, so clamp with `max(0, size - block)`). Then decode and split lines, discarding the first, possibly partial, line when you did not start at byte 0. Binary mode is needed because text-mode files only allow seeking to positions that previous `tell()` calls returned. Section 7.3 has the function.

### 4.4 Copying, moving, archiving and compressing: `shutil` and `gzip`

`shutil` ("shell utilities") does what `cp`, `mv` and `tar` do:

- `shutil.copy2(src, dst)` copies a file **with its metadata** (modification time, permissions); `shutil.copy` copies contents and permissions only; `shutil.copytree(src, dst)` copies a directory tree.
- `shutil.move(src, dst)` renames, or copies and deletes when the destination is on another file system.
- `shutil.rmtree(path)` deletes a directory tree recursively. **There is no undo and no trash can**; print what you would delete first (the `--dry-run` idea of the lab).
- `shutil.make_archive(base_name, "gztar", root_dir=...)` creates a `.tar.gz` of a directory; `"zip"` creates a `.zip`.
- `shutil.disk_usage(path)` and `shutil.which("tool")` you met earlier.

The `gzip` module reads and writes compressed files with the same interface as `open`: `gzip.open(path, "rt", encoding="utf-8")` reads a `.gz` file as text and `gzip.open(path, "wb")` writes compressed bytes. To compress a file without loading it whole, stream it: `with open(src, "rb") as s, gzip.open(dst, "wb") as d: shutil.copyfileobj(s, d)`. Log text typically compresses by a factor of ten or more.

### 4.5 File ages and timestamps

`path.stat()` returns a result object with `st_size` (bytes), `st_mode` (type and permissions), and three times: `st_mtime` (last **modification** of content), `st_atime` (last access) and `st_ctime` (on Linux, last change of metadata or content; on Windows, creation time). For "how old is this file" use **`st_mtime`**. All times are **seconds since the Unix epoch** (1970-01-01 00:00 UTC) as floats.

Two ways to compute an age. With raw numbers: `age_days = (time.time() - st.st_mtime) / 86400`. With dates, using aware UTC datetimes as in C05-L05: `datetime.fromtimestamp(st.st_mtime, tz=timezone.utc)` and subtract from `datetime.now(timezone.utc)`. The first is simpler for thresholds ("older than 7 days": `st_mtime < time.time() - 7 * 86400`); the second is better when you must print or compare dates. Beware that copying a file normally gives the copy a new mtime (use `copy2` to keep the original) and that restoring from backup or `git checkout` can set times to "now", which is why a file name that contains its date is often a more reliable age than `mtime`.

### 4.6 Temporary files and atomic writes

Suppose a script rewrites `/etc/brewbase/targets.json`, which another program reads. With `open(path, "w")` the file is **truncated to zero bytes the instant it is opened** and then filled gradually. If the script crashes, the disk fills or the machine loses power halfway, the file stays empty or truncated, and the reader loads garbage. Even without a crash, a reader that opens the file during the write sees a partial file.

**Atomic** means "all or nothing": observers see either the complete old file or the complete new file, never something in between. The standard recipe:

1. Create a temporary file **in the same directory** as the target (same file system) with `tempfile.mkstemp(dir=target.parent)`.
2. Write all the data to it, flush, and optionally `os.fsync` so the data is on disk.
3. Rename it over the target with `os.replace(tmp, target)`. On one file system a rename is atomic on Linux (and, in practice, on Windows): the name switches from the old content to the new in one step, and readers that already had the old file open keep reading the old content.
4. If anything fails, delete the temporary file and re-raise, so a failed run leaves the original untouched and no litter.

The temporary file must be in the same directory because renaming across file systems is not atomic (it becomes copy and delete). `os.replace` overwrites an existing target silently on every platform, which is why it is preferred over `os.rename` (which fails on Windows if the target exists). The same pattern makes archiving safe: write `x.log.gz` as a temporary file and rename it only when complete, so an interrupted run never leaves a truncated `.gz` that a later run would trust.

`tempfile` has more tools: `tempfile.TemporaryDirectory()` as a context manager creates a directory and **deletes it with its contents** on exit, the right tool for scratch space and for tests; `tempfile.NamedTemporaryFile(delete=False)` gives a named file you manage yourself. They pick unpredictable names, which also avoids a class of security problems with fixed names in `/tmp`.

### 4.7 Idempotent file operations

A script is **idempotent** if running it twice gives the same final state as running it once. Cron jobs run twice, runs get retried after a failure, and learners press Enter twice. Design file scripts so a repeat is harmless: `mkdir(exist_ok=True)`, `unlink(missing_ok=True)`, "compress only logs that are not already compressed", "keep the newest N" (a second run finds nothing more to delete), and write results with the atomic pattern. The opposite design ("append a line every run", "delete oldest then rename the rest") makes every retry change the world a little further.

A related safety habit: **dry-run first.** Print what would be copied, deleted or renamed, with a flag that skips the actual change. Reading the plan costs seconds; restoring deleted files costs hours.

### 4.8 Permissions and ownership from Python

`os.chmod(path, 0o640)` sets permission bits, using an octal number (a leading `0o`). `path.stat().st_mode` carries them, and `stat.S_IMODE(mode)` and `stat.filemode(mode)` turn them into `0o640` and `-rw-r-----`. `os.chown(path, uid, gid)` changes the owner (it needs root). Windows has only a read-only flag, so `chmod` there cannot express Unix permissions.

When should a script change permissions at all? Mostly when it **creates** a sensitive file: pass the right mode at creation, for example `os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)` or call `os.chmod` on the temporary file before the rename, so the secret is never briefly world-readable. For anything that is system policy (who owns the logs, which group may read them) leave it to the operating system's tools: umask, `chown`, systemd's `User=` and `LogsDirectory=`, packaging, configuration management (C02-L04, C02-L07). A script that quietly changes ownership across a tree is hard to audit.

### 4.9 Cross-platform paths and WSL2 gotchas

- **Separators and drives.** Windows uses `\` and drive letters (`C:\Users\you`); Linux uses `/` and one root. Use `pathlib` joins and never build paths by string concatenation. `Path.as_posix()` gives the `/` form for displaying or storing paths in data.
- **Case.** Linux file names are case-sensitive (`App.log` and `app.log` are two files); Windows and default macOS volumes are case-insensitive. A script tested on one can fail on the other.
- **Line endings** differ (section 4.2): `newline="\n"` when writing for Linux.
- **WSL2.** Inside WSL2 your Windows drives appear as `/mnt/c/...`. Files on the Linux side (`/home/you/...`) are fast and behave like Linux. Files under `/mnt/c` cross a translation layer: reading many small files is much slower, `chmod` has limited effect unless the drive is mounted with metadata, and permissions and timestamps may not behave as you expect. Do your lab work in your Linux home directory, not under `/mnt/c`.
- **Locked files.** Windows refuses to delete or rename a file that another process has open; Linux allows it (the data stays until the last handle closes). A log rotation that works on Linux can fail on Windows for this reason.
- **Home and temp.** `Path.home()` and `tempfile.gettempdir()` find the right places on every OS; do not hard-code `/home/you` or `/tmp`.

### Key terms

- **`pathlib.Path`:** an object representing a file-system path, with methods to inspect and change it.
- **Glob pattern:** a wildcard such as `*.log` (`**` for any depth with `rglob`).
- **Context manager (`with`):** a block that guarantees clean-up, such as closing a file.
- **Encoding:** the rule that maps bytes to characters; UTF-8 is the one to use.
- **Lazy iteration:** producing items one at a time instead of loading all of them.
- **mtime:** last modification time, in seconds since the Unix epoch.
- **Atomic write:** a write that readers see as all-or-nothing, done by writing a temporary file and renaming it with `os.replace`.
- **Idempotent:** running twice gives the same final state as once.
- **Dry run:** a mode that prints the actions without performing them.

## 5. Architecture and working principles

### 5.1 What happens when you write a file

Writing in Python passes through several layers, and knowing them explains why `with` and `fsync` matter:

1. `f.write(text)` encodes the text to bytes and puts them in Python's **buffer** in your process. Nothing has reached the operating system yet.
2. When the buffer fills, or on `f.flush()` or when the file is closed, Python hands the bytes to the OS with a `write` system call. They now sit in the kernel's **page cache** in memory, and other programs reading the file already see them.
3. The kernel writes cache pages to the disk later, on its own schedule. `os.fsync(f.fileno())` asks it to do it now and wait.
4. `os.replace` is one metadata operation in the directory: it changes which data the name points to.

So the order for a safe replacement is: write, flush, fsync (when durability matters), then replace. If the process is killed after step 1, buffered data is lost; if the machine loses power after step 2 but before 3, data may be lost. Closing with `with` covers the first case; `fsync` the second.

### 5.2 Memory is the limit; streams are the answer

A 5 GB log needs 5 GB of RAM to `read()` and a few kilobytes to loop over. Whenever a script's memory use grows with the size of the input, ask whether it needs the whole file at once. Counting, filtering, summing and searching can all be done as a single pass in constant memory: keep a counter or a small dictionary of summaries, not the lines. Sorting and joining are the cases that need more, and then you either use a tool built for it or process in chunks.

### 5.3 Working principles

- `pathlib` for paths; `with open(..., encoding="utf-8")` for files; always name the encoding; add `errors="replace"` for logs.
- Iterate lines; do not slurp large files. Read the tail by seeking.
- Never write a file in place when someone may read it: temporary file, then `os.replace`.
- Compress and delete only what you have checked; dry-run first; make the operation idempotent.
- Use `copy2` to keep timestamps; use `mtime` (or the date in the name) for ages, in UTC.
- Handle the missing file as a normal case: `exists()`, `missing_ok=True`, or catch `FileNotFoundError`.
- Leave ownership and permission policy to the OS and configuration management; set restrictive modes when creating secrets.
- Test on a throwaway directory (`tempfile.TemporaryDirectory`), never on real logs.

## 6. Real-world engineering examples

These are illustrative scenarios of the kind operations teams meet regularly.

- **The 14 GB `readlines()`.** A report script called `f.readlines()` on the previous day's access log. It worked for months, then a traffic spike made the log 14 GB and the process was killed by the kernel's out-of-memory killer, taking a neighbouring service with it. Looping over the file used 12 MB.
- **The half-written config.** A tool rewrote a JSON target list with `open(path, "w")`. A reader polled the file every second; once in a few thousand runs it read an empty file and removed every target from monitoring. Writing a temporary file and `os.replace` removed the window entirely.
- **The cleanup that ate the archive.** A script deleted files older than 7 days from `logs/`. A later change started archiving to `logs/archive/`, still inside the scanned tree, and `rglob` matched the archives too, so each archive was deleted a week later. The fix scanned only the top level and was tested against a layout that included an `archive` directory.
- **Works on my laptop.** A parser opened logs without an encoding. On the developer's Linux laptop all was well; on a Windows build agent the default code page failed on the first accented character in a customer name. `encoding="utf-8"` everywhere ended the divergence.
- **Slow in WSL2.** A job scanning 200,000 small files under `/mnt/c/projects` took ten minutes; the same job on the Linux file system took under twenty seconds.

## 7. Technical demonstration

Run these in an empty scratch folder (they create `work/`). Outputs were recorded with CPython 3.13 on Windows with UTF-8 mode on and `newline="\n"` where the text says so; where the Linux output differs (path separators, permission bits) the text block shows the Linux form and the text says which lines were derived rather than recorded.

### 7.1 Paths, directories and globs

```python
from pathlib import Path

logs = Path("work") / "logs"
logs.mkdir(parents=True, exist_ok=True)
(logs / "orders-api").mkdir(exist_ok=True)
f = logs / "orders-api" / "app.log"
print(f, f.exists(), f.is_file(), logs.is_dir())
f.write_text("2026-11-13 INFO start\n2026-11-13 ERROR boom\n", encoding="utf-8")
print(f.exists(), f.stat().st_size, f.read_text(encoding="utf-8").splitlines())
(logs / "orders-api" / "app.log.1").write_text("old\n", encoding="utf-8")
(logs / "notes.txt").write_text("hi\n", encoding="utf-8")
print(sorted(p.name for p in logs.iterdir()))
print(sorted(str(p) for p in logs.glob("*.txt")))
print(sorted(str(p) for p in logs.rglob("app.log*")))
print(f.name, f.stem, f.suffix, f.parent.name, f.with_suffix(".txt").name)
try:
    (logs / "nope" / "x").read_text()
except FileNotFoundError as e:
    print("FileNotFoundError:", e.errno, e.strerror)
```

```text
work/logs/orders-api/app.log False False True
True 44 ['2026-11-13 INFO start', '2026-11-13 ERROR boom']
['notes.txt', 'orders-api']
['work/logs/notes.txt']
['work/logs/orders-api/app.log', 'work/logs/orders-api/app.log.1']
app.log app .log orders-api app.txt
FileNotFoundError: 2 No such file or directory
```

(Recorded on Windows, which prints `work\logs\...`; the block above shows the Linux form. The size is also operating-system dependent: the two lines are 22 bytes each, so Linux writes **44** bytes, while the Windows run recorded **46** because text mode wrote each `\n` as `\r\n`. Run `print(f.stat().st_size)` on your machine; that difference is the point of the newline note in section 4.2.) Notice also that `f.exists()` was `False` before the first write.

### 7.2 Reading, writing, encodings, bad bytes

```python
from pathlib import Path

p = Path("work/sample.log")
with open(p, "w", encoding="utf-8", newline="\n") as f:
    f.write("line one\n")
    f.write("café two\n")
    print("line three", file=f)
with open(p, "a", encoding="utf-8", newline="\n") as f:
    f.write("line four\n")
print(f.closed)
with open(p, encoding="utf-8") as f:
    for n, line in enumerate(f, start=1):
        print(n, repr(line.rstrip("\n")))
data = p.read_bytes()
print(len(data), data[:12])

bad = Path("work/bad.log")
bad.write_bytes(b"ok line\nbad \xff\xfe byte\nlast\n")
try:
    bad.read_text(encoding="utf-8")
except UnicodeDecodeError as e:
    print("UnicodeDecodeError:", e.reason, "at byte", e.start)
print(bad.read_text(encoding="utf-8", errors="replace").splitlines())
try:
    open(p, "x", encoding="utf-8")
except FileExistsError:
    print("FileExistsError")
```

```text
True
1 'line one'
2 'café two'
3 'line three'
4 'line four'
40 b'line one\ncaf'
UnicodeDecodeError: invalid start byte at byte 12
['ok line', 'bad �� byte', 'last']
FileExistsError
```

`f.closed` is `True` after the `with` block. The file has 40 bytes but 39 characters: `é` is two bytes in UTF-8, so `café two\n` is 10 bytes, and 9 + 10 + 11 + 10 = 40. The two invalid bytes `\xff\xfe` became two replacement characters instead of stopping the script; decoding failed at byte 12 (`ok line\n` is 8 bytes and `bad ` adds 4).

### 7.3 Big files: stream the lines, read the tail

```python
import os
from pathlib import Path

big = Path("work/big.log")
with open(big, "w", encoding="utf-8", newline="\n") as f:
    for i in range(1, 100001):
        f.write(f"2026-11-13T10:00:{i % 60:02d} INFO request {i}\n")
print(big.stat().st_size)

def tail(path, n=3, block=4096):
    """Return the last n lines of a file without reading the rest."""
    with open(path, "rb") as f:
        f.seek(0, os.SEEK_END)
        size = f.tell()
        f.seek(max(0, size - block))
        data = f.read()
    return data.decode("utf-8", errors="replace").splitlines()[-n:]

print(tail(big))
count = 0
with open(big, encoding="utf-8") as f:
    for line in f:
        if line.endswith("0\n"):
            count += 1
print(count)
```

```text
3888895
['2026-11-13T10:00:38 INFO request 99998', '2026-11-13T10:00:39 INFO request 99999', '2026-11-13T10:00:40 INFO request 100000']
10000
```

The file is about 3.7 MiB; the tail read 4,096 bytes and the line loop held one line at a time. Ten thousand of the 100,000 request numbers end in `0`. (The size was recorded with `newline="\n"`, so it is the same on Linux.)

### 7.4 Copy, move, compress, archive, age

```python
import gzip, os, shutil, tarfile, time
from pathlib import Path

big = Path("work/big.log")
shutil.copy2(big, "work/big-copy.log")
print(big.stat().st_mtime == Path("work/big-copy.log").stat().st_mtime)
shutil.move("work/big-copy.log", "work/moved.log")
print(Path("work/big-copy.log").exists(), Path("work/moved.log").exists())

with open(big, "rb") as src, gzip.open("work/big.log.gz", "wb") as dst:
    shutil.copyfileobj(src, dst)
print(Path("work/big.log.gz").stat().st_size < big.stat().st_size / 5)
with gzip.open("work/big.log.gz", "rt", encoding="utf-8") as f:
    print(f.readline().rstrip())

archive = shutil.make_archive("work/logs-backup", "gztar", root_dir="work/logs")
print(Path(archive).name, sorted(tarfile.open(archive).getnames())[:4])

three_days_ago = time.time() - 3 * 86400
os.utime("work/moved.log", (three_days_ago, three_days_ago))       # pretend it is old
age_days = (time.time() - Path("work/moved.log").stat().st_mtime) / 86400
print(round(age_days, 1), age_days > 2)

Path("work/moved.log").unlink()
Path("work/moved.log").unlink(missing_ok=True)      # second delete: no error
shutil.rmtree("work/logs")
print(Path("work/logs").exists())
```

```text
True
False True
True
2026-11-13T10:00:01 INFO request 1
logs-backup.tar.gz ['.', './notes.txt', './orders-api', './orders-api/app.log']
3.0 True
False
```

`copy2` kept the timestamp (first line `True`), a plain `copy` would not have. `move` removed the source. The 3.7 MiB log compressed to well under a fifth of its size, and the archive names are relative to `root_dir`, so unpacking recreates `orders-api/app.log` without a `work/logs` prefix. `os.utime` sets times so that age logic can be tested without waiting three days.

### 7.5 Atomic writes with a temporary file

```python
import json, os, tempfile
from pathlib import Path

def write_atomic(path, text):
    """Replace path with text so readers see the old file or the complete new one."""
    path = Path(path)
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=".tmp-", suffix=".json")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
    except BaseException:
        Path(tmp).unlink(missing_ok=True)
        raise

target = Path("work/state.json")
target.write_text('{"version": 1}\n', encoding="utf-8")
write_atomic(target, json.dumps({"version": 2}) + "\n")
print(target.read_text().strip(), sorted(p.name for p in Path("work").glob(".tmp-*")))
try:
    write_atomic(target, object())               # not a string: the write fails
except TypeError as e:
    print("TypeError:", e)
print(target.read_text().strip(), sorted(p.name for p in Path("work").glob(".tmp-*")))

with tempfile.TemporaryDirectory() as d:
    (Path(d) / "x").write_text("x")
    print(Path(d, "x").exists())
print(Path(d).exists())
```

```text
{"version": 2} []
TypeError: write() argument must be str, not object
True
False
{"version": 2} []
```

(The `TypeError` text was recorded on CPython 3.13 and may read differently on other versions: do not match on it; the important fact is that after the failure `state.json` still holds version 2 and no `.tmp-` file is left.) The temporary directory vanished when the `with` block ended.

### 7.6 Permissions

```python
import os, stat
from pathlib import Path

t = Path("work/script.sh")
t.write_text("#!/bin/sh\n")
os.chmod(t, 0o750)
mode = t.stat().st_mode
print(oct(stat.S_IMODE(mode)), stat.filemode(mode))
```

```text
0o750 -rwxr-x---
```

This is the Linux result (derived: `stat.filemode(0o100750)` was run on Windows and gives `-rwxr-x---`; the real `chmod` could not be observed there, because Windows keeps only a read-only flag and reported `0o666`). `750` means owner read, write, execute; group read and execute; others nothing.

### 7.7 Command-line options in 10 lines

The lab script takes `--days` and `--dry-run`. The standard-library `argparse` module parses options (C05-L15 covers it fully):

```python
import argparse

parser = argparse.ArgumentParser(description="Compress old logs")
parser.add_argument("logdir")
parser.add_argument("--days", type=int, default=7, help="compress logs older than this")
parser.add_argument("--dry-run", action="store_true", help="print the plan only")
args = parser.parse_args()
print(args.logdir, args.days, args.dry_run)
```

```bash
python3 arg.py logs --days 3 --dry-run
python3 arg.py
python3 arg.py logs --days x; echo "exit $?"
```

```text
logs 3 True
usage: arg.py [-h] [--days DAYS] [--dry-run] logdir
arg.py: error: the following arguments are required: logdir
usage: arg.py [-h] [--days DAYS] [--dry-run] logdir
arg.py: error: argument --days: invalid int value: 'x'
exit 2
```

`argparse` converts types (`type=int`), supplies defaults, builds `--help` and exits with status 2 and a usage message on bad input; `--dry-run` becomes `args.dry_run` (a boolean).

## 8. Hands-on lab

The full lab is in [`../labs/LAB06_Log_Archiver_For_Brewbase_Services/README.md`](../labs/LAB06_Log_Archiver_For_Brewbase_Services/README.md). Summary:

- **Objective:** write `archive_logs.py` that compresses Brewbase service logs older than N days into dated `.gz` files, keeps only the newest M archives per service, and supports `--dry-run`.
- **Environment and cost:** ubu1 or WSL2 (tier `local`); free; about 75 minutes.
- **You will:** start from a generated tree of three services with 15 daily logs each (with real modification times), use `pathlib` and `glob` to find candidates, compress with `gzip` through a temporary file and `os.replace`, keep the original modification time, prune old archives, and make a second run change nothing.
- **Validation:** `check.sh` builds a fresh sandbox, takes a checksum snapshot, runs `--dry-run` and verifies that nothing changed, then runs for real and verifies the exact file sets, the decompressed content and the absence of temporary files, and finally runs again and verifies that the state is identical.

**Browser practice:** the in-browser Python has a virtual filesystem, so the file-handling code of this lesson runs there; timestamp behaviour there may differ from a real Linux file system, so the lab itself needs a terminal.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `UnicodeDecodeError: 'utf-8' codec can't decode byte 0xff` | Log with invalid bytes | `open(..., encoding="utf-8", errors="replace")` for logs |
| Works on Linux, `UnicodeEncodeError`/garbled text on Windows | No encoding given; default is a legacy code page | Always `encoding="utf-8"` |
| `MemoryError`, or the process is killed on a big log | `read()`/`readlines()` of the whole file | `for line in f:` |
| File is empty after a script crashed | `open(path, "w")` truncated it before the data was written | Atomic write: temporary file in the same directory, then `os.replace` |
| `FileNotFoundError` on a path that "exists" | Relative path resolved against the current directory, not the script's | Use absolute paths or `Path(__file__).parent / "x"`; print `Path.cwd()` |
| `FileExistsError` from `mkdir` | Directory already exists | `mkdir(parents=True, exist_ok=True)` |
| `PermissionError` | Not the owner, read-only file, or the file is open in another program (Windows) | Check `ls -l`/ownership; close the other program; run as the right user |
| `OSError: [Errno 18] Invalid cross-device link` | `os.rename`/`os.replace` between file systems | Create the temporary file in the target's directory |
| `rglob` also matched archives or hidden files | Pattern too broad, tree includes archive directories | Use `glob` for one level, filter with `.suffix`, test with a tree that has an `archive/` directory |
| Run twice, second run deletes more | Not idempotent | Define the target state ("newest M") rather than a delta; test by running twice |
| `\r` characters in a file made on Windows | Text mode writes `\r\n` | `newline="\n"` when writing for Linux |
| Slow file operations in WSL2 | Working under `/mnt/c` | Work in the Linux home directory |
| `shutil.rmtree` removed the wrong directory | Variable pointed somewhere unexpected | Print and confirm the path first; refuse `/`, home and empty strings; dry-run |

## 10. Best practices

- Use `pathlib.Path` for every path; join with `/`, never with string concatenation.
- Open text files with `with open(..., encoding="utf-8")`; add `errors="replace"` when reading logs.
- Stream big files line by line; read the tail with `seek`; never `read()` a log.
- Replace files atomically with a temporary file in the same directory and `os.replace`; delete the temporary file on failure.
- Compress to a temporary name and rename when complete, so an interrupted run leaves no corrupt archive.
- Make operations idempotent and provide `--dry-run`; run it first.
- Use `copy2` to keep timestamps; judge age by `st_mtime` (or a date in the name) using UTC.
- Treat "file missing" as expected: `missing_ok=True`, `exists_ok`, or catch `FileNotFoundError`.
- Test on temporary directories, never on real data; build fixtures with `os.utime` so ages are exact.
- Let the OS and configuration management own permissions and ownership; use restrictive modes for secrets you create.

## 11. Knowledge check

1. Why should you always pass `encoding="utf-8"` to `open`, and what does `errors="replace"` change? When is `errors="replace"` a bad idea?
2. What is the difference between `Path("a").glob("*.log")` and `Path("a").rglob("*.log")`? Which matches `a/b/c.log`?
3. Explain why `for line in f:` can process a 20 GB file on a machine with 2 GB of RAM while `f.readlines()` cannot.
4. A script opens `/etc/brewbase/targets.json` with mode `"w"` and then crashes while writing. What state is the file in, and why? Describe the safe replacement procedure in four steps.
5. Why must the temporary file be created in the same directory as the target? What does `os.replace` do that `os.rename` may not?
6. Write the condition that is true for a file whose last modification was more than 7 days ago, using `st_mtime` and `time.time()`.
7. What does `shutil.copy2` keep that `shutil.copy` does not, and why does that matter for an age-based cleanup?
8. Scenario: your log-cleanup script works on your Linux laptop but a Windows colleague reports that deleting a log fails with `PermissionError` and that files written by the script have `\r\n` line endings. Explain both observations and one fix for each.
9. Write Python (or describe) the three-line check you would run to confirm that `archive_logs.py` is idempotent.
10. Why is `Path("/var/log") / user_supplied_name` risky, and how would you guard against it?

## 12. Practical assignment

**Task: a log-tree disk report.** The Brewbase platform team wants a nightly report of where log space goes. Write `disk_report.py ROOT OUTPUT_JSON [--days N]`. The tree below `ROOT` has one directory per service (`orders-api`, `menu-api`, `web`) and may contain a few files directly in `ROOT`.

1. Walk the tree with `pathlib` (no `os.walk`, no `subprocess`) and collect every regular file once.
2. Print the number of files and the total size in a human-readable form with 1024-based units (`KiB`, `MiB`, `GiB`, one decimal).
3. Print the total size for each top-level directory (files directly in `ROOT` count under `.`), directories in alphabetical order.
4. Print the three largest files as paths relative to `ROOT` with `/` separators; ties broken by file name.
5. Count and list (in the JSON) the files whose modification time is older than `--days` days (default 7).
6. Write the complete report as JSON to `OUTPUT_JSON` **atomically** (temporary file in the same directory, `os.replace`), without leaving temporary files behind even if writing fails.
7. Exit 0 on success; exit 2 with a message on standard error when `ROOT` is not a directory. Do not read any file's content: sizes and times come from `stat()`.

Use this script to build the test tree (a fixed set of sizes and ages):

```python
"""Build a small log tree: make_tree.py ROOT"""
import os, sys, time
from pathlib import Path

root = Path(sys.argv[1])
now = time.time()
SPEC = [  # (relative path, size in bytes, age in days)
    ("orders-api/app-20261110.log", 5000, 3), ("orders-api/app-20261105.log", 9000, 8),
    ("orders-api/app-20261101.log", 7000, 12), ("menu-api/app-20261112.log", 1200, 1),
    ("menu-api/app-20261031.log", 3000, 13), ("web/access-20261111.log", 20000, 2),
    ("web/access-20261030.log", 15000, 14), ("web/notes.txt", 100, 30),
]
for rel, size, age in SPEC:
    p = root / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_bytes(b"x" * size)
    os.utime(p, (now - age * 86400, now - age * 86400))
print(f"created {len(SPEC)} files under {root}")
```

**Acceptance criteria:** on that tree with `--days 7` the report shows 8 files and 58.9 KiB, per-directory totals `menu-api` 4.1 KiB, `orders-api` 20.5 KiB, `web` 34.3 KiB, the three largest files `web/access-20261111.log`, `web/access-20261030.log`, `orders-api/app-20261105.log`, and 5 files older than 7 days; the JSON file parses and contains the same facts; running twice gives the same result; no `.tmp-` files remain afterwards, also when `OUTPUT_JSON` is in a directory you make unwritable or when the JSON serialisation is forced to fail; a missing `ROOT` gives exit 2.

Hints: [`../exercises/L06_hints.md`](../exercises/L06_hints.md) · Reference solution: [`../exercises/L06_solution.md`](../exercises/L06_solution.md) · Knowledge-check answers: [`../exercises/L06_answers.md`](../exercises/L06_answers.md)

## 13. Lesson summary

- `pathlib.Path` joins with `/`, inspects (`exists`, `stat`, `is_file`), lists (`iterdir`, `glob`, `rglob`) and changes (`mkdir`, `unlink`, `read_text`, `write_text`) paths on every OS; `glob` is one level, `rglob` the whole tree.
- Open files with `with open(path, mode, encoding="utf-8")`; `"w"` truncates, `"a"` appends, `"x"` refuses to overwrite; `errors="replace"` survives bad bytes in logs; text mode translates newlines (`newline="\n"` for Linux files).
- Iterate `for line in f` to process any size in constant memory; read the tail with `seek` in binary mode.
- `shutil` copies (`copy2` keeps timestamps), moves, archives and deletes; `gzip` compresses; `rmtree` has no undo, so dry-run first.
- Age comes from `st_mtime` (seconds since the epoch): `st_mtime < time.time() - days * 86400`.
- Atomic write: temporary file in the same directory, flush (and `fsync`), `os.replace`; clean up on failure. The same idea protects archives.
- Idempotent scripts reach a defined target state, so reruns change nothing; make `--dry-run` a habit.
- Permissions policy belongs to the OS; set strict modes on secrets you create. Windows, Linux and WSL2 differ in separators, case, line endings, locking and speed under `/mnt/c`.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Python Tutorial (official)](https://docs.python.org/3/tutorial/) (Python Software Foundation): section 7.2, "Reading and Writing Files", and the library documentation for `pathlib`, `shutil` and `tempfile`.
- [Automate the Boring Stuff with Python](https://automatetheboringstuff.com/) (Al Sweigart): the chapters on reading and writing files and on organizing files show similar tasks step by step.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the shell and data wrangling lectures complement file handling from the command line.
