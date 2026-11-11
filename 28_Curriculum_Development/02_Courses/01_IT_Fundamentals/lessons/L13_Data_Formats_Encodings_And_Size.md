---
id: C01-L13
course: C01
module: C01-M5
title: Data - formats, encodings and size
level: foundation
type: mixed
estimated_minutes: 90
prerequisites: [C01-L11]
environment: local-vm
cost: "Free"
tools: ["Ubuntu 24.04 LTS Desktop VM from C01-L05", "GNOME Terminal with bash 5.2", "file 5.45, iconv (glibc 2.39), hexdump (bsdextrautils), gzip 1.12 - preinstalled on Ubuntu 24.04", "python3 3.12 (preinstalled on Ubuntu 24.04)", "Text Editor (gnome-text-editor)"]
diagrams: []
labs: [C01-LAB13]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Data - formats, encodings and size

## 1. Lesson introduction

On Monday morning Brewbase's new menu goes live on the website. By 08:05 customers are writing in: the menu says **"CafÃ© au lait"** and **"CrÃ¨me brÃ»lÃ©e latte"**. Nobody typed those letters. The menu was correct in the manager's spreadsheet. Somewhere between the spreadsheet, an export file, a script and the web page, two programs disagreed about how letters become bytes.

The same week, a script that counts available menu items reports **zero**, although the file says `yes` next to almost every item. And a backup disk that "should last a year" is 80% full after four months.

These are everyday failures, and they all come from three questions this lesson answers:

- **What shape is the data?** Fixed rows, flexible documents, or free-form content such as photos.
- **How is it written down?** CSV, JSON, YAML or XML; which character encoding; which line endings.
- **How big is it, and how is it kept safe?** Compression, growth, retention, encryption, personal data.

**The problem this lesson solves:** if you can only see what an editor shows you, you cannot explain why a good file breaks a good tool. After this lesson you will look at the actual bytes, name the fault and fix it.

## 2. Prerequisites

- **Bytes, hexadecimal and ASCII** from [C01-L01](L01_What_A_Computer_Does_With_Data_And_Instructions.md): a byte holds 0-255, two hex digits write one byte, `A` is 65 (0x41).
- **The terminal and the `file` command** from C01-L07: you can open a terminal in your VM and use `cd`, `ls -l` and `file`.
- **JSON at a glance** from C01-L11: objects `{}`, arrays `[]`, keys and values.
- **Your Ubuntu 24.04 Desktop VM** from C01-L05, with a snapshot you can return to.

**Self-check:**
1. What is 0x41 in decimal, and which letter is it in ASCII?
2. In `{"name": "Espresso", "sizes": ["single", "double"]}`, which part is an array?
3. Which command reports what kind of content a file holds, whatever its extension?

(Answers: 65, `A`; `["single", "double"]`; `file`.)

## 3. Learning objectives

After this lesson you will be able to:

1. **Classify** data as structured, semi-structured or unstructured, with examples from Brewbase.
2. **Compare** CSV, JSON, YAML and XML for the same small data set and choose one for a given job.
3. **Explain** character encodings (ASCII, Unicode, UTF-8, legacy code pages) and **diagnose** garbled text caused by an encoding mismatch.
4. **Identify** LF, CRLF and CR line endings and **fix** a file whose line endings break a Linux tool.
5. **Estimate** data size and the effect of compression, and **distinguish** data at rest from data in transit, explaining why both are protected.

## 4. Conceptual explanation

### 4.1 What "data" means to an engineer

**Data** is recorded information: an order, a price, a photo, a log line. Inside a computer it is always a sequence of bytes (C01-L01). The bytes are only useful because writer and reader agree on what they mean, and that agreement has layers:

| Layer | Question | Example |
|---|---|---|
| Shape | How is the information organised? | A table of menu items with a name and a price |
| Format | How is that shape written down? | CSV, JSON, YAML, XML, JPEG, PDF |
| Encoding | How are the characters turned into bytes? | ASCII, UTF-8, Windows-1252 |
| Storage and transport | Where do the bytes live and how do they move? | A file, a database, an HTTP response |

A fault at any layer breaks the chain. "CafÃ©" is an encoding fault; "zero available items" is a line-ending fault; the full backup disk is a size fault.

### 4.2 Structured, semi-structured and unstructured data

**Structured data** has a fixed layout: every record has the same fields, in the same order, with the same type, like a spreadsheet where each row is an order and each column has one meaning. Relational databases (next lesson) hold structured data. *Brewbase:* the menu (item number, name, category, price, available), the orders table, the staff rota.

**Semi-structured data** labels each value, but records may differ (one order has a `notes` field, another does not) and values can nest inside other values. JSON, YAML and XML are the usual containers. *Brewbase:* the JSON body the app sends when a customer orders (with a list of extras such as `"oat milk"`), the JSON lines each service logs, YAML deployment configuration.

**Unstructured data** has no field layout a program can rely on. It still has a file format (a JPEG has an exact byte layout), but the *meaning* (what the photo shows, what a review says) is not in labelled fields. *Brewbase:* drink photos, free-text reviews, scanned supplier invoices, recorded support calls.

| | Structured | Semi-structured | Unstructured |
|---|---|---|---|
| Layout | Fixed columns | Labelled fields that vary and nest | None |
| Typical home | Relational database, CSV | JSON/YAML/XML files, document databases, logs | File or object storage |
| Easy question | "Revenue per day?" | "Which orders had oat milk?" | "Which photos show a latte?" (needs special tools) |

The edges blur: a CSV with a free-text "comment" column is structured outside and unstructured inside that field. What matters is recognising what you hold, because that decides which tools and storage fit.

### 4.3 Four text formats side by side

A **data format** is a set of rules for writing data down. The four you will meet most are *text* formats: you can read them in a text editor. Here is the same piece of the Brewbase menu in each. Prices are in **cents** (hundredths of the currency unit, so 240 means 2.40): whole numbers avoid the fraction rounding errors from C01-L01.

**CSV (comma-separated values)**

```text
id,name,price_cents
1,Espresso,240
6,Café au lait,320
8,Crème brûlée latte,420
```

One record per line, fields separated by commas, usually a **header line** naming the columns. There are no types: `240` is three characters until a program decides it is a number. A field containing a comma must be quoted: `17,"Pain au chocolat, warm",260`. CSV cannot nest (several allergens per item need extra columns or a second file). Beware variants: spreadsheets in countries that write `3,20` for three-point-two often use semicolons as the separator.

**JSON (JavaScript Object Notation)**

```json
[
  {"id": 1, "name": "Espresso", "price_cents": 240},
  {"id": 6, "name": "Café au lait", "price_cents": 320},
  {"id": 8, "name": "Crème brûlée latte", "price_cents": 420}
]
```

`[ ]` is an **array** (ordered list), `{ }` an **object** (`"key": value` pairs). Values are typed: strings in double quotes, numbers, `true`/`false`, `null`, arrays, objects; `240` is a number, `"240"` a string. Nesting is natural (`"allergens": ["milk"]`). It is strict: double-quoted keys, no trailing commas, no comments. The JSON standard (RFC 8259) requires UTF-8 for JSON exchanged between systems. It is the language of web APIs (C01-L11) and of much tool output and logging.

**YAML (YAML Ain't Markup Language)**

```yaml
- id: 1
  name: Espresso
  price_cents: 240
- id: 6
  name: Café au lait
  price_cents: 320
- id: 8
  name: Crème brûlée latte
  price_cents: 420
```

Structure comes from **indentation** (spaces, never tabs); each `- ` starts a list item; `#` starts a comment. It is easy for people to write, which is why Kubernetes manifests, GitHub Actions workflows, Ansible playbooks and Docker Compose files use it. It also *guesses types*: with the widely used Python YAML library, `available: no` becomes the boolean false, `version: 1.10` becomes the number 1.1, and `zip: 01234` becomes 668 (read as octal). Quoting (`"no"`, `"1.10"`) prevents this. Full rules are in C06-L14.

**XML (Extensible Markup Language)**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<menu>
  <item id="1"><name>Espresso</name><price_cents>240</price_cents></item>
  <item id="6"><name>Café au lait</name><price_cents>320</price_cents></item>
  <item id="8"><name>Crème brûlée latte</name><price_cents>420</price_cents></item>
</menu>
```

Values sit between named **tags**, and tags can carry **attributes** (`id="1"`). XML can be validated against a formal schema and its first line can declare the encoding, but it is wordy. It is still everywhere: a `.docx` file is a zip archive of XML files, Maven `pom.xml` and .NET project files are XML, CI tools write test reports in XML, and older enterprise web services exchange it.

**Comparison.** Sizes were measured by saving each example above as UTF-8 with LF line endings:

| | CSV | JSON | YAML | XML |
|---|---|---|---|---|
| Size of the example | 83 bytes | 180 bytes | 150 bytes | 294 bytes |
| Types | No | Yes | Yes (guessed) | No (text unless a schema says otherwise) |
| Nesting | No | Yes | Yes | Yes |
| Comments | No | No | Yes | Yes |
| Typical DevOps use | Exports, reports, bulk loads | APIs, logs, tool output | Configuration, CI/CD, Kubernetes | Build files, test reports, older integrations |

CSV is smallest because column names appear once; JSON and YAML repeat every key in every record; XML repeats every tag twice. For three items it does not matter; for ten million log lines it can multiply the storage bill (section 6).

### 4.4 Characters, Unicode and encodings

Encoding problems are confusing only when the terms are mixed up, so here they are precisely:

- A **character** is a unit of text: `é`, `7`, `€`, ☕.
- A **character set** lists characters and gives each a number, its **code point**.
- An **encoding** is the rule that turns code points into bytes and back.

**ASCII** (1960s) is both a character set and its encoding: 128 characters (English letters, digits, punctuation, control codes such as line feed), numbered 0-127, one byte each. No `é`, no `€`, no Hindi, Chinese or Arabic.

**Legacy code pages** used the spare byte values 128-255 for extra characters, differently per region. Two you will meet: **ISO-8859-1 (Latin-1)** for Western European letters, and Microsoft's **Windows-1252** (CP1252), which extends Latin-1 with curly quotes and `€` in the range 0x80-0x9F. In both, `é` is the single byte 0xE9. In a Greek or Cyrillic code page the same byte 0xE9 is a different letter. A plain file does not say which code page wrote it, so readers guess.

**Unicode** ended the guessing game by giving every character of every writing system one code point, written `U+` plus hex: `A` is U+0041, `é` U+00E9, `€` U+20AC, ☕ U+2615. There is room for over a million.

Unicode does not say how to store code points as bytes. The encoding that won is **UTF-8**:

- Code points 0-127 are **one byte, identical to ASCII**, so every ASCII file is already valid UTF-8.
- Everything else takes **two to four bytes**. The first byte announces the length; each following byte starts with the bits `10`, so programs can check the sequence is valid.

| Character | Code point | UTF-8 bytes | Bytes | Windows-1252 |
|---|---|---|---|---|
| A | U+0041 | 41 | 1 | 41 |
| é | U+00E9 | c3 a9 | 2 | e9 |
| € | U+20AC | e2 82 ac | 3 | 80 |
| ☕ | U+2615 | e2 98 95 | 3 | not available |

(Byte values produced with Python's built-in encoders.)

Two more names: **UTF-16** stores most characters in two bytes; some Windows tools save "Unicode" text as UTF-16, doubling the size of English text and confusing Linux tools. A **BOM** (byte order mark) is an invisible marker at the start of a file, `ef bb bf` in UTF-8; spreadsheets often add it to "CSV UTF-8" files, and a careless script may then fail to find the first column's name because it starts with those hidden bytes.

**Rule for this programme: UTF-8 without a BOM for every text file you create**, stated explicitly whenever you exchange files.

### 4.5 Mojibake: how "Café" becomes "CafÃ©"

Garbled text from an encoding mismatch is called **mojibake** (Japanese, roughly "character transformation"). The cause is always the same: **the writer and the reader used different encodings.** The bytes are intact; they are being interpreted wrongly. It happens in two directions:

**UTF-8 read as Windows-1252.** "Café" in UTF-8 is `43 61 66 c3 a9`. A Windows-1252 reader takes one byte per character: 0xC3 is `Ã`, 0xA9 is `©`, giving **CafÃ©**. Signs: `Ã` or `â€` plus another symbol, text longer than it should be. Typical cause: a UTF-8 CSV opened by a spreadsheet that assumes the old Windows code page, or a web page served without declaring UTF-8.

| Correct | Displayed when UTF-8 is read as Windows-1252 |
|---|---|
| é | Ã© |
| è | Ã¨ |
| € | â‚¬ |
| ' (curly apostrophe, U+2019) | â€™ |

**Windows-1252 read as UTF-8.** "Café" in Windows-1252 is `43 61 66 e9`. To a UTF-8 reader 0xE9 announces a three-byte character, but the next byte is not a continuation byte, so the data is **invalid UTF-8**. You see the replacement character **Caf�** (U+FFFD), a missing letter, or an error such as Python's `'utf-8' codec can't decode byte 0xe9`.

**Double encoding.** If text damaged in the first direction is *saved again as UTF-8*, the damage becomes permanent: the file now really contains the UTF-8 bytes for `Ã` and `©` (`c3 83 c2 a9`), and every program shows "CafÃ©" because that is what the file says. That is what happened to the Brewbase website. Converting "to UTF-8" again cannot help; you must reverse the wrong step.

**Diagnosis in four steps:**

1. **Look at the bytes, not the screen:** `hexdump -C file`. `c3 a9` is UTF-8 `é`; a lone `e9` is Windows-1252/Latin-1 `é`; `c3 83 c2 a9` is double-encoded.
2. **Ask `file` for a first guess:** "UTF-8 text", "ISO-8859 text" (a single-byte code page) or "ASCII text". It is a guess from the bytes, not proof.
3. **Test validity:** `iconv -f UTF-8 -t UTF-8 file > /dev/null` succeeds only if the whole file is valid UTF-8.
4. **Convert once:** `iconv -f WINDOWS-1252 -t UTF-8 old.csv > new.csv` (`-f` the encoding the file *is* in, `-t` the one you want), then check again.

### 4.6 Line endings: LF, CRLF and CR

The end of a line in a text file is marked by invisible **control characters** inherited from typewriters: **CR** (carriage return, 0x0D, written `\r`, "go back to the start of the line") and **LF** (line feed, 0x0A, written `\n`, "go down a line"). Systems chose different conventions decades ago:

| Convention | Bytes at each line end | Used by |
|---|---|---|
| **LF** | `0a` | Linux, macOS, server tools, Git repositories by convention |
| **CRLF** | `0d 0a` | Windows programs and exports |
| **CR** | `0d` | Classic Mac OS before 2001; a few old spreadsheet and device exports |

What goes wrong on Linux:

- **CRLF:** Linux tools end a line at LF only, so each line keeps a hidden CR at the end of its last field: `yes` becomes `yes\r`. Searches for lines ending in `yes` find nothing, comparisons fail, and Bash scripts saved on Windows fail with `cd: $'/tmp\r': No such file or directory` or `/bin/bash^M: bad interpreter`. (`^M` is how terminals show CR.)
- **CR only:** there is no LF at all, so the whole file is **one line**: `wc -l` reports 0 and the rows merge. In a terminal each CR sends the cursor back to the start of the line, so every row overwrites the previous one.
- The reverse also happens: Windows Notepad before 2018 showed LF-only files as one long line.

**See them:** `cat -A file` shows CR as `^M` and each line end as `$`; `hexdump -C` shows `0d 0a` or `0a`; `file` often adds "with CRLF line terminators", but not for every file type, so do not rely on it alone.

**Fix them:** `sed -i 's/\r$//' file` removes the CR before each LF (CRLF → LF); `tr '\r' '\n' < in > out` turns every CR into LF (CR → LF). `dos2unix` does the CRLF case but is not installed by default. Prevent the problem by setting your editor to LF for scripts and configuration; Git can enforce it per repository (C09).

### 4.7 Compression in outline

**Compression** stores the same information in fewer bytes. **Lossless** compression (the only kind used for text and data) finds repetition and writes it briefly: a log where every line starts `2026-11-12T08:15:00Z INFO order=` can replace each repeat with a short reference to "the same 32 bytes as before". Text, CSV, JSON and logs often shrink 4 to 20 times. Data with no repetition (already-compressed JPEG, MP3 or ZIP files, encrypted data) does not shrink and can grow slightly from the added header. The **compression ratio** is original size ÷ compressed size.

| | **zip** | **gzip** |
|---|---|---|
| Holds | Many files and folders, each compressed separately | One stream of bytes (one file) |
| Typical name | `menu-photos.zip` | `access.log.gz`; with `tar` for folders: `backup.tar.gz` |
| Where you meet it | "Compress" menus on Windows and macOS; `.docx` and `.jar` files are zip archives | Linux log rotation, downloads, web servers compressing responses |
| Linux commands | `zip`, `unzip` | `gzip`, `gunzip`, `zcat` |

Newer formats such as `xz` and `zstd` trade speed for size differently; the idea is the same.

### 4.8 Size, growth, retention and backups

**Size = number of records × bytes per record.** A Brewbase order as one JSON log line is about 300 bytes. With 50 shops taking about 400 orders a day each:

```text
50 shops × 400 orders × 300 bytes = 6,000,000 bytes = 6 MB per day
6 MB/day × 365 days               = 2,190 MB ≈ 2.2 GB per year (decimal units)
```

That is modest, but the same orders also produce access logs, metrics, copies and backups, and every one of them grows daily. **Growth** (bytes added per day) is the number to track.

**Retention** is how long each kind of data is kept: for example 30 days of debug logs, 13 months of order history for year-on-year comparison, longer for financial records where the law requires it. Data kept "just in case" costs money and, if it is personal, creates risk.

**Backups** exist because the original can be lost: a disk dies, someone runs `DELETE` without `WHERE` (C01-L14), ransomware encrypts a server, a bad release corrupts records. A backup is a separate copy, made regularly, stored where the same failure cannot reach it, and **tested by restoring it**; an untested backup is only a hope. Backups grow too and need retention rules. Course C24 designs them properly.

### 4.9 Data at rest and data in transit

**Data at rest** is stored: on a laptop SSD, a server disk, in a database, in a backup. The threat is someone getting the storage itself: a stolen laptop, a discarded disk, a copied backup, a storage bucket left open. Protection: **encryption at rest** (the bytes are stored scrambled with a key, useless without it) such as full-disk encryption (LUKS, offered by the Ubuntu installer; BitLocker on Windows; FileVault on macOS), database and cloud-storage encryption, encrypted backups; plus access control (Linux permissions, C02-L07).

**Data in transit** is moving: browser to web server, service to database, server to backup storage. The threat is someone on the path reading or changing it (public Wi-Fi, a compromised router). Protection: **encryption in transit**, almost always **TLS**, the protocol behind HTTPS, which also lets the client verify the server. Database connections, internal service calls and backup transfers need it too.

**Encryption in outline:** an algorithm combines data with a **key** to produce unreadable output that only a key holder can reverse. Encoding (UTF-8, Base64) and compression are *not* encryption; anyone can reverse them. TLS is covered in C04, keys and secrets in C21.

**Why both?** They stop different attackers. HTTPS does nothing for a stolen backup disk; disk encryption does nothing for a password sent over plain HTTP. Data spends its life alternating between rest and transit, so it needs both.

### 4.10 Personal data and privacy in outline

**Personal data** is information about an identifiable person: name, email, phone, address, location, loyalty number, order history, IP address, a photo of a face. Some kinds are especially sensitive (payment cards, health, government ID numbers). Brewbase's loyalty app holds names, emails and order histories, and engineers meet that data daily in logs, test databases and debug dumps.

Many places have data-protection laws (for example the GDPR in the EU and UK, India's Digital Personal Data Protection Act 2023, California's CCPA). Details differ, and your organisation's privacy team decides how they apply; this is not legal advice. The engineering habits are similar everywhere:

- **Collect only what you need** (data minimisation): a first name for the cup, not a date of birth.
- **Keep it only as long as needed,** then delete it, including from logs and backups where rules require.
- **Protect it** at rest and in transit, and limit who can read it.
- **Keep it where it belongs:** mask emails and card numbers in logs; never copy production customer data into test environments without anonymising it.
- **Avoid holding payment card numbers at all:** card data has its own industry standard (PCI DSS), and most companies leave it to a payment provider.

### Key terms

| Term | Meaning | Often confused with |
|---|---|---|
| Structured / semi-structured / unstructured | Fixed typed fields / labelled flexible fields / no field layout | "In a file" vs "in a database" (format is not the point) |
| CSV, JSON, YAML, XML | Text formats: flat rows / typed nested values / indented config / tagged elements | Each other's strengths (only JSON and YAML have types) |
| Code point | Unicode's number for a character (U+00E9 for é) | The bytes that store it |
| Encoding | Rule turning characters into bytes (UTF-8, Windows-1252) | Encryption (encoding hides nothing) |
| UTF-8 | Unicode encoding with 1-4 bytes per character; ASCII-compatible | Unicode itself (the character set) |
| Code page | Legacy one-byte encoding for one group of languages | UTF-8 |
| Mojibake | Garbled text from decoding with the wrong encoding | A corrupted file (the bytes are usually intact) |
| LF / CRLF / CR | Line-end bytes `0a` / `0d 0a` / `0d` | Visible characters |
| Compression ratio | Original size ÷ compressed size | Percentage saved |
| At rest / in transit | Stored data / moving data | Each other: both need protection |
| Retention | How long a kind of data is kept | Backup (a recovery copy) |
| Personal data | Information about an identifiable person | Only "secret" data (an email address counts) |

## 5. Architecture and working principles

This lesson has no syllabus diagram; the flows are short enough to show as text.

### 5.1 The journey of a piece of text

```text
 [Spreadsheet] --encode (choice 1)--> [bytes in a file] --copy/upload--> [server disk]
                                                                              |
 [Web page] <--decode (choice 2)-- [script reads the file] <--------------- bytes
```

1. The spreadsheet holds characters. Saving **encodes** them into bytes: choice 1.
2. The bytes are copied, emailed or uploaded. Nothing changes on the way.
3. The reading program **decodes** bytes into characters: choice 2, usually an *assumption* built into the program, not information in the file.
4. Same choices: correct text. Different choices: mojibake. Damaged text saved again: permanent damage.

Because a plain text file does not record its encoding, use the places that do: the XML declaration (`encoding="UTF-8"`), the HTTP header `Content-Type: application/json; charset=utf-8`, a database's configured encoding, and written agreements between teams.

### 5.2 How a Linux tool reads a "line"

`grep`, `wc`, `sort`, `awk` and Bash's `read` work line by line. They scan the bytes for **0x0A** (LF), the only byte they treat as end of line:

1. Read bytes up to the next 0x0A.
2. Everything before it is "the line", **including a 0x0D (CR) just before it**.
3. Process the line and continue after the 0x0A.

So to these tools a CRLF file is a normal file whose lines all end in an invisible extra character, and a CR-only file is one enormous line. Every symptom in section 4.6 follows from this rule.

### 5.3 How a format parser reads data

A **parser** reads a format and builds data from it: a CSV parser splits lines at commas (respecting quotes), a JSON parser checks every bracket, quote and comma, a YAML parser follows indentation and guesses types. Parsing happens *after* decoding, so failures arrive in a fixed order:

1. **Decoding** fails first: invalid UTF-8 stops the program before parsing starts.
2. **Parsing** fails next: missing quote, trailing comma, bad indentation, reported with a line number.
3. **Interpretation** fails last and silently: `yes\r` is not `yes`, `no` became false, `01234` became 668.

When a tool rejects a data file, check those three layers in that order.

## 6. Real-world engineering examples

**The spreadsheet round trip.** An operations team emails a UTF-8 product export to a supplier whose spreadsheet assumes Windows-1252. The supplier edits prices and saves; the file returns double-encoded and an import job writes 400 damaged product names into production. The on-call engineer runs `hexdump -C` on one line and sees `c3 83 c2 a9` where `c3 a9` belongs. The lasting fix is partly procedural: exports now carry a UTF-8 BOM (which that spreadsheet recognises) and the import job rejects names containing `Ã`.

**The script that worked on one laptop.** A developer writes a deployment script on Windows and commits it. The Linux build server fails with `/bin/bash^M: bad interpreter: No such file or directory`, yet it works on colleagues' Macs because their Git settings converted it. The team adds a repository rule that stores every `*.sh` file with LF endings (C09), so nobody depends on personal settings.

**The log volume surprise.** A team switches logs from plain text to JSON so the log platform can search fields. Lines grow from about 120 to about 450 bytes because every key repeats on every line. At 2,000 lines per second that is 2,000 × 450 × 86,400 ≈ 78 GB a day instead of about 21 GB. Compression shrinks what is stored, but network traffic and the platform's per-gigabyte ingestion charge follow the uncompressed size. The team keeps JSON, drops two verbose fields and sets debug logs to 7-day retention.

## 7. Technical demonstration

All commands are for the **Ubuntu 24.04 Desktop VM** (GNOME Terminal, bash). Open a terminal (Ctrl+Alt+T) and make a scratch folder:

```bash
mkdir -p ~/c01-l13-demo && cd ~/c01-l13-demo
```

No output means success. Two pieces of shell syntax appear below: `>` sends a command's output into a file (creating or overwriting it) and `|` (pipe) feeds one command's output into the next. The shell is taught properly in C02-L03.

### 7.1 Characters and bytes

```bash
printf 'Café\n' > cafe.txt
wc -c cafe.txt
wc -m cafe.txt
```

```text
6 cafe.txt
5 cafe.txt
```

`printf` writes exactly what you give it (`\n` is LF). `wc -c` counts **bytes**, `wc -m` **characters** (using your locale, which is UTF-8 on Ubuntu Desktop): five characters including the line feed take six bytes, because `é` is two bytes in UTF-8.

### 7.2 Look at the bytes

```bash
hexdump -C cafe.txt
```

```text
00000000  43 61 66 c3 a9 0a                                 |Caf...|
00000006
```

The first column is the **offset** (position) in hex; the middle shows each byte (`43 61 66` "Caf", `c3 a9` UTF-8 `é`, `0a` LF); the right column shows printable ASCII bytes as characters and others as `.`; the last line is the total length in hex. `hexdump` is preinstalled on Ubuntu (package `bsdextrautils`); `od -c` is an alternative found on every Linux system.

### 7.3 The same word in a legacy code page

```bash
printf 'Café\n' | iconv -f UTF-8 -t WINDOWS-1252 > cafe-1252.txt
hexdump -C cafe-1252.txt
file cafe.txt cafe-1252.txt
```

```text
00000000  43 61 66 e9 0a                                    |Caf..|
00000005
cafe.txt:      Unicode text, UTF-8 text
cafe-1252.txt: ISO-8859 text
```

`iconv -f` (from) and `-t` (to) name the encodings. In Windows-1252 `é` is the single byte `e9`. `file` says "ISO-8859 text" because Latin-1 and Windows-1252 agree on this byte and it cannot tell them apart. (The `file` wording here comes from a newer `file` release; Ubuntu 24.04's `file` 5.45 may phrase it slightly differently.)

### 7.4 Make both kinds of mojibake on purpose

```bash
cat cafe-1252.txt
iconv -f UTF-8 -t UTF-8 cafe-1252.txt
iconv -f WINDOWS-1252 -t UTF-8 cafe.txt
```

```text
Caf�
iconv: illegal input sequence at position 3
CafÃ©
```

1. The terminal expects UTF-8, gets the invalid byte `e9`, and draws `�`.
2. Reading the file as UTF-8 fails at byte 3 (counting from 0: C, a, f, then 0xE9). This is the quickest whole-file validity test.
3. Reading the *correct* UTF-8 file as Windows-1252 gives exactly the "CafÃ©" from the introduction.

**Common errors:** if `iconv` says a conversion is unsupported, the encoding name is misspelt (`iconv -l` lists valid names; `WINDOWS-1252` and `CP1252` both work). Never write `iconv ... file > file`: the shell empties the file before `iconv` reads it. Write to a new file, then rename it with `mv`.

### 7.5 See and fix line endings

```bash
printf 'one\r\ntwo\r\n' > crlf.txt
cat -A crlf.txt
file crlf.txt
```

```text
one^M$
two^M$
crlf.txt: ASCII text, with CRLF line terminators
```

Now a script saved with Windows line endings:

```bash
printf '#!/bin/bash\r\ncd /tmp\r\necho "Now in: $(pwd)"\r\n' > goto-tmp.sh
bash goto-tmp.sh
```

```text
goto-tmp.sh: line 2: cd: $'/tmp\r': No such file or directory
Now in: /home/learner/c01-l13-demo
```

Bash looked for a folder called `/tmp` plus a CR (it writes it as `$'/tmp\r'` to show the hidden character), failed, carried on, and stayed where it was. Your own user name replaces `learner`. Fix and rerun:

```bash
sed -i 's/\r$//' goto-tmp.sh
cat -A goto-tmp.sh
bash goto-tmp.sh
```

```text
#!/bin/bash$
cd /tmp$
echo "Now in: $(pwd)"$
Now in: /tmp
```

`sed -i` edits the file in place; `s/\r$//` means "replace a CR at the end of a line with nothing".

### 7.6 Validate JSON

Save the JSON example from section 4.3 as `excerpt.json` with Text Editor (which saves UTF-8 with LF by default), then let Python's built-in JSON tool parse it and print it back:

```bash
python3 -m json.tool excerpt.json
```

```text
[
    {
        "id": 1,
        "name": "Espresso",
        "price_cents": 240
    },
    {
        "id": 6,
        "name": "Café au lait",
        "price_cents": 320
    },
    {
        "id": 8,
        "name": "Crème brûlée latte",
        "price_cents": 420
    }
]
```

Printed back means valid. By default the tool writes non-ASCII characters as JSON escapes (`é` is code point U+00E9, `é`): the same text written with ASCII only. Add `--no-ensure-ascii` to see the characters themselves. Now delete the comma after `"Espresso"` on line 2, save and run the command again:

```text
Expecting ',' delimiter: line 2 column 32 (char 33)
```

The line and column show where the parser gave up; the mistake is there or just before it. A file that is not valid UTF-8 fails earlier, with a message such as `'utf-8' codec can't decode byte 0xe9 in position 79: invalid continuation byte` (section 5.3).

### 7.7 Measure compression

```bash
for i in $(seq 1 10000); do echo "2026-11-12T08:15:00Z INFO order=$i item=6 qty=1 status=PLACED"; done > orders.log
head -c 100000 /dev/urandom > random.bin
gzip -k orders.log random.bin
ls -l orders.log* random.bin*
```

```text
-rw-rw-r-- 1 learner learner 638894 Nov 12 09:20 orders.log
-rw-rw-r-- 1 learner learner  25753 Nov 12 09:20 orders.log.gz
-rw-rw-r-- 1 learner learner 100000 Nov 12 09:20 random.bin
-rw-rw-r-- 1 learner learner 100049 Nov 12 09:20 random.bin.gz
```

The loop writes 10,000 similar log lines (`seq 1 10000` counts from 1 to 10,000). `head -c 100000 /dev/urandom` takes 100,000 random bytes from the kernel: data with no repetition. `gzip -k` compresses each file into a `.gz` copy and keeps the original. Names, dates and the exact `.gz` sizes can differ slightly on your machine, but the pattern will not: the log shrinks about **25 times** (638,894 ÷ 25,753 ≈ 24.8) and the random file **grows** a little. `zcat orders.log.gz | head -n 2` reads a compressed file without unpacking it.

Clean up: `cd ~ && rm -r ~/c01-l13-demo`.

## 8. Hands-on lab

Full lab: [`../labs/LAB13_Why_Does_The_Menu_Say_Cafe/README.md`](../labs/LAB13_Why_Does_The_Menu_Say_Cafe/README.md).

- **Objective:** write a Brewbase menu excerpt as CSV, JSON and YAML, then diagnose and repair two broken files: a menu export from the old Windows till (wrong encoding *and* CRLF endings) and a specials list whose rows merge on Linux (CR-only endings).
- **Environment and cost:** your Ubuntu 24.04 Desktop VM (`local-vm`), free, about 40 minutes, preinstalled tools only.
- **Broken start:** `setup.sh` puts the faulty files in `~/c01-lab13`. You start from symptoms ("the menu shows Caf�", "grep finds 0 available items", "wc -l says 0 lines") and find causes with `file`, `cat -A`, `hexdump -C` and `iconv`.
- **Validation:** `bash check.sh` prints PASS/FAIL per requirement and exits 0 only when all pass. Your repaired `menu.csv` is loaded into a database in C01-LAB14.
- **Cleanup:** `bash cleanup.sh` removes `~/c01-lab13`.

**Browser practice:** this lesson's page offers the same lab in an in-browser Linux terminal.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `Ã©`, `Ã¨`, `â€™` in text | UTF-8 read as Windows-1252 (and possibly saved that way) | Open/import as UTF-8. If the file itself holds `c3 83 c2 a9`, reverse the wrong step on a copy: `iconv -f UTF-8 -t WINDOWS-1252 in > out` restores the original bytes |
| `�` or `can't decode byte 0xe9` | Windows-1252/Latin-1 read as UTF-8 | `iconv -f WINDOWS-1252 -t UTF-8 in > out` |
| English text twice the expected size, `00` between letters in `hexdump` | Saved as UTF-16 | `iconv -f UTF-16 -t UTF-8 in > out` |
| First column name "not found" | UTF-8 BOM at the start | Save without BOM, or `sed -i '1s/^\xEF\xBB\xBF//' file` |
| `grep 'yes$'` finds nothing; last-field comparisons fail | CRLF endings | `sed -i 's/\r$//' file` |
| `$'\r': command not found`, `/bin/bash^M: bad interpreter` | Script saved with CRLF | Same `sed` fix; set the editor to LF |
| `wc -l` says 0; rows overwrite each other | CR-only endings | `tr '\r' '\n' < in > out` |
| File empty after `iconv in > in` | The shell truncated it first | Write to a new file, then `mv` |
| `Ã©` appears *after* your fix | Converted a file that was already UTF-8 (or converted twice) | Start again from the original (re-run setup or restore your copy), convert once |
| YAML `no` became false, `1.10` became 1.1 | YAML type guessing | Quote: `"no"`, `"1.10"` |
| Compressed backup barely smaller | Data already compressed or encrypted | Expected; compress before encrypting |

**Debugging procedure for "the file looks wrong":** (1) copy it; (2) `file`; (3) `hexdump -C file | head`; (4) `cat -A file | head`; (5) `iconv -f UTF-8 -t UTF-8 file > /dev/null`; (6) fix one thing and check again.

**Security mistakes:** treating Base64 or any encoding as protection; pasting customer data into tickets or test files; skipping TLS on "internal" networks; keeping personal data in logs forever.

## 10. Best practices

- **UTF-8 without BOM everywhere** (files, databases, APIs, terminals), stated in every data-exchange agreement.
- **LF line endings** for scripts and configuration; set the editor once and let the repository enforce it (C09).
- **Make meaning explicit:** CSV header rows, units in names (`price_cents`, `timeout_seconds`), ISO 8601 date-times (`2026-11-12T08:15:00Z`), money as whole numbers of the smallest unit.
- **Pick the format for the job:** CSV for flat bulk data, JSON for APIs and machine-written records, YAML for hand-written configuration, XML when a tool or partner requires it.
- **Validate at the boundary:** check encoding, syntax and expected fields when data enters your system; rejecting a bad file is cheaper than cleaning a database.
- **Estimate growth and set retention** for every kind of data before you start storing it.
- **Encrypt at rest and in transit by default;** keep personal data minimal, masked in logs and out of test environments.

## 11. Knowledge check

1. **(Multiple choice)** A folder of drink photos, a JSON order request from the app, and the orders table in a database are, in that order:
   a) structured, semi-structured, unstructured b) unstructured, semi-structured, structured c) unstructured, structured, semi-structured d) semi-structured, unstructured, structured
2. **(Multiple choice)** How many bytes does `Crème` take in UTF-8?
   a) 5 b) 6 c) 7 d) 10
3. **(Conceptual)** Explain the difference between Unicode and UTF-8 in two sentences.
4. **(Comparison)** Choose CSV, JSON or YAML for each, with one reason: (a) a nightly export of 2 million order rows for the finance team's spreadsheet; (b) an API response describing one order with a list of extras; (c) a deployment configuration engineers edit by hand and want to comment.
5. **(Scenario)** `hexdump -C` on a menu line shows `43 61 66 c3 83 c2 a9` and every program displays "CafÃ©". What happened to this file, and why does converting it "to UTF-8" again not help?
6. **(Practical)** On Ubuntu, `grep -c ',yes$' menu.csv` prints `0` although `cat menu.csv` shows lines ending in `,yes`. Which command confirms the cause, what output do you expect, and which command fixes it?
7. **(Practical)** `wc -l specials.csv` prints `0 specials.csv`, but the file is 75 bytes long. What is the likely cause and the fix?
8. **(Calculation)** A service writes 500 JSON log lines per second, 400 bytes each. How many GB (decimal) is that per day, and roughly how much after gzip if it compresses 10 times?
9. **(Conceptual)** Name one threat that encryption at rest stops and one that encryption in transit stops, using Brewbase examples.
10. **(Scenario)** A developer wants to copy last month's production orders database, including customer emails, to their laptop to test a report. Name two privacy problems and one safer alternative.

Answers with explanations: [`../exercises/L13_answers.md`](../exercises/L13_answers.md)

## 12. Practical assignment

**A data-exchange specification for Brewbase's delivery partner.** Every night Brewbase sends a delivery partner its menu; every hour the partner sends back the orders it took. The trial failed twice: once because the partner's files arrived in Windows-1252 with CRLF endings, once because a price written `3,20` split one CSV field into two.

Write `exchange-spec.md`, one page that both companies' engineers could follow:

1. **Classification:** classify, with one sentence each, the menu; the hourly order file; drink photos for the partner's app; the partner's free-text customer complaints; the JSON webhook the partner calls when an order is cancelled; Brewbase's service logs.
2. **Formats:** the format for the nightly menu and for the hourly order file, each with a reason based on the data's shape and one complete example record valid in that format.
3. **Encoding rules:** encoding, BOM rule, line ending, separator and quoting, number and money format, date-time format, each stated precisely enough to test.
4. **Acceptance checks:** at least three Linux commands the receiver runs on every file before import, each with its passing result.
5. **Size estimate:** up to 3,000 orders a day at about 250 bytes each: daily and yearly volume in MB (decimal), and yearly volume after gzip at 8:1, with working.
6. **Protection and privacy:** the personal-data fields, protection in transit and at rest, and a retention period for order files with a one-line reason.

**Acceptance criteria:**
- All six classifications match section 4.2 and give a reason.
- Both example records are valid (JSON passes `python3 -m json.tool`; CSV has as many fields as its header).
- The rules name UTF-8, a BOM rule, LF endings and an ISO 8601 date-time format; nothing says "the usual".
- Each acceptance check is a real command that would have failed on the trial's broken files.
- The size estimate is within 5% of the reference, with units on every number.
- At least two personal-data fields are named, with both at-rest and in-transit protection.

Hints (open only after a real attempt): [`../exercises/L13_hints.md`](../exercises/L13_hints.md) · Reference solution (open last): [`../exercises/L13_solution.md`](../exercises/L13_solution.md)

## 13. Lesson summary

- Data is **structured** (fixed fields), **semi-structured** (labelled, flexible, nested) or **unstructured** (photos, free text); Brewbase has all three.
- **CSV** is compact and flat, **JSON** typed and nested (the API language), **YAML** readable configuration that guesses types, **XML** verbose and schema-friendly.
- **Unicode** numbers every character; **UTF-8** stores those numbers in 1-4 bytes and is ASCII-compatible; legacy **code pages** such as Windows-1252 use one byte and differ by region.
- **Mojibake** means writer and reader used different encodings: `Ã©` is UTF-8 read as Windows-1252, `�` is the reverse. Check bytes with `hexdump -C`, test with `iconv -f UTF-8 -t UTF-8`, convert once with `iconv`.
- Linux ends lines with **LF**. **CRLF** leaves a hidden `\r` on each line; **CR-only** makes one long line. `cat -A` shows them; `sed 's/\r$//'` and `tr '\r' '\n'` fix them.
- Size = records × bytes per record. Text compresses well with **gzip**/**zip**; compressed or encrypted data does not. Set **retention** and keep tested **backups**.
- Protect data **at rest** (disk, database, backup encryption) and **in transit** (TLS), and treat **personal data** minimally.

## 14. Further learning

Optional. Our lesson is complete without these.

- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the data-wrangling lecture shows more ways to slice and transform text on the command line.
- [Crash Course Computer Science](https://www.youtube.com/playlist?list=PL8dPuuaLjXtNlUrzyH5r6jN9ulIgZBpdo) (PBS Digital Studios): the episodes on files and on compression explain formats and how compression finds repetition.
- [Tech Fundamentals](https://learn.cantrill.io/p/tech-fundamentals) (Adrian Cantrill): short sections on YAML, JSON and encryption that extend sections 4.3 and 4.9.
