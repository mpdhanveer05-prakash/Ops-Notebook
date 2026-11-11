---
id: C01-L01
course: C01
module: C01-M1
title: What a computer does with data and instructions
level: foundation
type: mixed
estimated_minutes: 75
prerequisites: []
environment: local
cost: "Free"
tools: ["Your computer's file manager (File Explorer, Finder or Files)", "A text editor (Notepad, TextEdit in plain-text mode, or gedit)", "A calculator"]
diagrams: [C01-D01]
labs: [C01-LAB01]
browser: {runtime: drill, mode: practice, engine: DRILL-NUMBERS}
deprecations: []
status: draft
last_reviewed: 2026-11-11
validated_on: null
---

# What a computer does with data and instructions

## 1. Lesson introduction

You send a photo to a friend. A few seconds later it appears on their phone, the same colours, the same faces. Nothing physical travelled: no paper, no film. What moved was a long list of numbers, and two computers agreed on what those numbers meant.

Everything you will learn on this programme, from Linux servers to Kubernetes clusters to cloud bills, rests on that idea. A computer stores **data** as numbers, follows **instructions** that are also numbers, and does it billions of times a second. Engineers who understand this reason about problems that confuse everyone else:

- "The disk says 1 TB, but the server reports 931 GB. Did we lose 69 GB?" (No. Section 4.3 explains why.)
- "The log file is 2 GB, but it only has 10 million lines. Is that right?" (You will be able to estimate it.)
- "Why did this text turn into `Ã©` characters after we moved it to another system?" (A first look here; the full story is in C01-L13.)

**The problem this lesson solves:** without a clear picture of what data *is*, sizes, speeds and formats look like magic, and every later topic (storage, networking, memory limits, cloud costs) becomes a list of facts to memorise. With the picture, they become things you can work out.

## 2. Prerequisites

None. This is the first lesson of the first course. You need a computer you can use, a text editor and a calculator.

**Self-check (no wrong answers yet; just notice what you already think):**
1. Roughly how many photos do you think fit in 1 GB?
2. Is a "megabyte" a thousand thousand bytes, or something else?
3. When you save a document, where does it go?

You will be able to answer all three precisely by the end of the lesson.

## 3. Learning objectives

After this lesson you will be able to:

1. **Describe** the input, processing, storage and output cycle using an everyday task such as sending a photo.
2. **Convert** between bits, bytes, kilobytes, megabytes and gigabytes, and **explain** the difference between decimal units (kB, MB, GB) and binary units (KiB, MiB, GiB).
3. **Explain** how text, numbers, images and sound are represented as binary data, and **estimate** the raw size of each.
4. **Write** a byte in binary, decimal and hexadecimal.
5. **Describe** the stored-program idea and the fetch-decode-execute cycle in plain language.

## 4. Conceptual explanation

### 4.1 Four things every computer does

Whatever the device (laptop, phone, a server in a data centre, the controller in a washing machine), it does four things:

| Step | What happens | Sending a photo |
|---|---|---|
| **Input** | Data comes in from the outside world | The camera sensor measures light |
| **Processing** | Instructions transform the data | The phone compresses the image into a JPEG file |
| **Storage** | Data is kept for later | The JPEG is saved in the phone's storage |
| **Output** | Results go back out | The photo is shown on screen, then sent over the network |

Most real tasks loop through these steps many times. Sending the photo is itself input (your tap), processing (the messaging app packages the file), output (the network card transmits it) and, on your friend's phone, input again.

### 4.2 Bits and bytes

A computer's hardware can reliably tell two states apart: a voltage that is high or low, a tiny region of a disk magnetised one way or the other, a memory cell charged or not. We write those two states as **1** and **0**. One such 0-or-1 value is a **bit** (short for *binary digit*).

One bit can only say two things (yes/no, on/off). To represent more, we group bits. Each extra bit doubles the number of possible patterns:

| Bits | Patterns | Example use |
|---|---|---|
| 1 | 2 | on/off |
| 2 | 4 | north, east, south, west |
| 8 | 256 | one character of English text, or one shade of one colour |
| 16 | 65,536 | one sample of CD-quality sound |
| 32 | about 4.3 billion | an IPv4 network address (Course C04) |
| 64 | about 18 quintillion | memory addresses in a modern CPU |

A group of **8 bits** is a **byte**. The byte is the unit almost everything is measured in: file sizes, memory, disk capacity, network transfers. (Network *speeds* are the exception: they are usually quoted in bits per second, so a "100 Mbit/s" connection moves at most 12.5 megabytes per second. Watch for the lowercase **b** in Mbps.)

### 4.3 Counting in binary

Decimal (base 10), the system you grew up with, uses ten digits and each position is worth ten times the one to its right: 352 means 3 × 100 + 5 × 10 + 2 × 1.

Binary (base 2) uses two digits and each position is worth **twice** the one to its right. For one byte, the positions are worth:

| Position value | 128 | 64 | 32 | 16 | 8 | 4 | 2 | 1 |
|---|---|---|---|---|---|---|---|---|
| Bits of 77 | 0 | 1 | 0 | 0 | 1 | 1 | 0 | 1 |

64 + 8 + 4 + 1 = 77, so 77 in binary is **01001101**. The smallest byte is 00000000 (0) and the largest is 11111111 (128 + 64 + 32 + 16 + 8 + 4 + 2 + 1 = **255**). That is why you will meet the number 255 again and again: in network masks such as 255.255.255.0, in colour values, in file permissions.

**Converting decimal to binary by hand:** go down the position values from 128. If the value fits in what is left, write 1 and subtract it; otherwise write 0.

Example, 200: 128 fits (72 left) → 1; 64 fits (8 left) → 1; 32 no → 0; 16 no → 0; 8 fits (0 left) → 1; 4, 2, 1 no → 0 0 0. Result: **11001000**.

### 4.4 Hexadecimal: a shorter way to write bytes

Long rows of 0s and 1s are hard for people to read. **Hexadecimal** (base 16, "hex") uses sixteen digits, 0-9 then A-F (A = 10 ... F = 15). One hex digit stands for exactly 4 bits, so one byte is always exactly two hex digits:

```text
Binary:  0100 1101
Hex:        4    D      → 0x4D (the 0x prefix means "this is hex")
Decimal:  77
```

You will see hex everywhere in engineering: memory addresses (`0x7ffd5e8c`), colours in web pages (`#FF8800`), network hardware addresses (`3c:22:fb:9a:10:4e`), file checksums (`sha256: 9f86d0...`), and Git commit IDs (Course C09). You don't need to do hex arithmetic in your head; you need to recognise it and convert with a calculator when it matters.

### 4.5 How big is big? Units and the 1000 vs 1024 confusion

Two families of units exist, and both are in daily use:

| Decimal (SI) | Bytes | Binary (IEC) | Bytes |
|---|---|---|---|
| kilobyte (kB) | 1,000 | kibibyte (KiB) | 1,024 |
| megabyte (MB) | 1,000,000 | mebibyte (MiB) | 1,048,576 |
| gigabyte (GB) | 1,000,000,000 | gibibyte (GiB) | 1,073,741,824 |
| terabyte (TB) | 10¹² | tebibyte (TiB) | about 1.0995 × 10¹² |

Why two? Computer memory is built in powers of two, so engineers historically used "kilo" loosely to mean 1,024. Disk and network makers use the decimal meaning, which is the international standard. The IEC names (KiB, MiB, GiB) were created so that both could be written unambiguously.

The difference grows with size: 2.4% at kilo, 4.9% at mega, 7.4% at giga, 10% at tera. That is the "missing" space on a new disk:

```text
A "1 TB" disk = 1,000,000,000,000 bytes
Divide by 1,073,741,824 (bytes per GiB) = 931.3 GiB
```

Nothing was lost. Windows shows this as "931 GB" but means GiB. macOS (since 2009) and most disk manufacturers use decimal GB. On Linux, it depends on the tool and its options: for example `df -h` shows binary units and `df -H` decimal. **Rule of thumb for this programme:** when an exact number matters (sizing a disk, a memory limit, a cloud bill), check which unit the tool means.

### 4.6 Everything is numbers: text, images and sound

**Text.** Each character is given a number by an agreed table called a **character encoding**. In the oldest common one, ASCII, `A` is 65 (0x41), `a` is 97 (0x61), the digit `7` is 55 (0x37), and a space is 32 (0x20). So the word `Hi` is stored as two bytes: 72, 105. Modern systems use **UTF-8**, which keeps the ASCII values for English letters and uses two to four bytes for other characters (é, ह, 中, emoji). If two programs disagree about the encoding, text turns into nonsense such as `Ã©`; C01-L13 explains exactly why.

**Images.** A digital image is a grid of **pixels**. Each pixel's colour is usually stored as three numbers: how much red, green and blue light, each from 0 to 255 (one byte each). A 1920 × 1080 screenshot therefore holds:

```text
1920 × 1080 pixels × 3 bytes = 6,220,800 bytes ≈ 6.2 MB (uncompressed)
```

Your actual screenshot file will probably be much smaller, because formats such as PNG and JPEG **compress** the data. PNG is lossless (the exact pixels can be restored); JPEG is lossy (it throws away detail people rarely notice).

**Sound.** A microphone produces a continuously changing voltage. The computer **samples** it many times a second and stores each sample as a number. CD-quality audio uses 44,100 samples per second, 16 bits per sample, two channels (stereo):

```text
44,100 × 16 bits × 2 = 1,411,200 bits per second = 176,400 bytes per second
One minute ≈ 10.6 MB uncompressed
```

Formats such as MP3, AAC and Opus compress this by roughly 10 times.

**Numbers.** Whole numbers are stored in binary using a fixed number of bytes (commonly 4 or 8). A 4-byte number can hold about 4.3 billion different values, which is why some old systems failed when counters passed 2,147,483,647 (the largest positive 4-byte value when half the range is used for negative numbers). Fractions are stored in a format called floating point, which is why some calculations show tiny rounding errors such as 0.1 + 0.2 = 0.30000000000000004.

### 4.7 Instructions are data too: the stored-program computer

So far we have talked about data. What tells the computer what to *do* with it? **Instructions**, and the key idea of every modern computer is that instructions are stored in memory **as numbers, just like data**. This is called the **stored-program** design. It is why you can install a new app: you are copying new instruction-numbers into storage, and the same hardware can then run them.

The part that runs instructions is the **CPU** (central processing unit). It repeats one simple loop:

1. **Fetch:** read the next instruction from memory. A small register called the program counter remembers where "next" is.
2. **Decode:** work out what the instruction means (for example "add these two numbers" or "compare these values").
3. **Execute:** do it, then move the program counter on (or jump elsewhere if the instruction says so).

A **clock** keeps the steps in time. A 3 GHz CPU's clock ticks 3 billion times per second. Modern CPUs overlap and parallelise this loop heavily (next lesson), but the basic cycle is the same.

**An analogy, then the accurate version.** Think of a kitchen. The recipe book on the shelf (storage) holds recipes (programs). The cook copies today's recipe onto the counter (memory), reads one step at a time (fetch), works out what it means (decode), and does it (execute), using ingredients from the counter (data) and putting results on plates (output). The analogy breaks down quickly: a real CPU has no idea what a "recipe" means; it only follows numeric instructions such as "add the value in register 1 to the value in register 2", one after another, extremely fast. The meaning comes from the people who wrote the program.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Bit | One binary digit, 0 or 1 | Byte (8 bits) |
| Byte | 8 bits; the basic unit of size | Bit, especially in network speeds (Mbps vs MB/s) |
| kB / MB / GB | Decimal units: 1,000 / 1,000,000 / 10⁹ bytes | KiB / MiB / GiB (1,024-based) |
| KiB / MiB / GiB | Binary units: 1,024 / 1,048,576 / 1,073,741,824 bytes | kB / MB / GB |
| Hexadecimal | Base-16 notation; two hex digits per byte | A different kind of data (it's only a way of writing numbers) |
| Character encoding | Agreed table mapping characters to numbers (ASCII, UTF-8) | Font (how a character looks) |
| Compression | Representing data with fewer bytes; lossless or lossy | Encryption (hiding data) |
| Stored-program computer | Design where instructions are stored in memory like data | "Program" meaning an app on a phone |
| Fetch-decode-execute | The CPU's basic instruction cycle | Boot process (what happens at power-on, C02-L23) |
| Clock speed | How many cycles per second the CPU's clock ticks (GHz) | Overall performance (which also depends on cores, cache and memory) |

## 5. Architecture and working principles

```mermaid
%% C01-D01 Input-process-storage-output cycle
flowchart LR
    IN["Input<br/>keyboard, camera,<br/>microphone, network"] --> CPU
    subgraph Computer
      CPU["Processing (CPU)<br/>fetch → decode → execute"]
      MEM["Memory (RAM)<br/>instructions + data<br/>being used now"]
      STO["Storage (SSD/HDD)<br/>files kept when<br/>power is off"]
      CPU <--> MEM
      MEM <--> STO
    end
    CPU --> OUT["Output<br/>screen, speaker,<br/>network, printer"]
```

*Figure C01-D01: the input-process-storage-output cycle.*

1. Input devices turn something in the outside world (a key press, light, sound, a network signal) into numbers.
2. The CPU fetches instructions from memory and executes them, reading and writing data in memory.
3. Memory holds what is in use right now; it is fast but loses its contents when power goes off.
4. Storage keeps files permanently; programs and data are copied from storage into memory before the CPU can use them.
5. Output devices turn numbers back into something people (or other computers) can use.

*Alt text: A flow diagram. Input devices feed the CPU; the CPU exchanges instructions and data with memory; memory exchanges data with storage; the CPU sends results to output devices.*

Two consequences you will meet again:

- **Programs must be loaded before they run.** Opening an application copies its instructions from storage into memory. When a server is "slow to start", this copying is often part of the reason.
- **Memory is limited and temporary.** When programs need more memory than exists, the operating system must cope (C02-L16 covers what Linux does), and anything only in memory is lost in a power cut. That is why databases write to storage before confirming that your order was saved (C01-L14).

## 6. Real-world engineering examples

**Capacity planning for logs.** An operations team keeps 30 days of application logs. Each log line is about 200 characters (about 200 bytes in UTF-8 English text), and the application writes 50 lines per second. Daily volume: 200 × 50 × 86,400 seconds ≈ 864,000,000 bytes ≈ 0.86 GB per day, about 26 GB for 30 days before compression. An engineer who can do this sum in two minutes can tell whether a 20 GiB disk will fill up before anyone gets paged.

**Explaining a "missing" disk to a manager.** A team buys servers with "4 TB" disks and the monitoring dashboard shows 3.6 "TB". Converting 4 × 10¹² bytes to TiB gives 3.64 TiB: the dashboard uses binary units. The disks are fine; the dashboard label should say TiB.

**Choosing image formats on a web site.** A shop's product photos are 4000 × 3000 pixels. Uncompressed, each would be 4000 × 3000 × 3 = 36 MB, far too large for a web page. Resized to 1200 × 900 and saved as JPEG, each is typically a few hundred kilobytes. Front-end engineers and the pipeline that publishes the site (Course C11) automate exactly this kind of conversion.

## 7. Technical demonstration

You can explore representations with tools already on your computer. The commands below use Python, which is installed on macOS and Linux and available from python.org or the Microsoft Store on Windows. (If you don't have Python yet, read along; you will install it properly in C05.)

Start Python's interactive prompt by typing `python3` (macOS/Linux) or `py` (Windows) in a terminal. The prompt `>>>` means Python is waiting for you.

```python
>>> bin(77)          # decimal to binary
'0b1001101'
>>> hex(77)          # decimal to hexadecimal
'0x4d'
>>> int('11001000', 2)   # binary to decimal
200
>>> int('ff', 16)        # hex to decimal
255
>>> ord('A'), ord('a'), ord(' ')     # the number behind a character
(65, 97, 32)
>>> 'Hi'.encode('utf-8')             # the bytes behind a piece of text
b'Hi'
>>> list('Hi'.encode('utf-8'))
[72, 105]
>>> list('é'.encode('utf-8'))        # non-English characters take more bytes in UTF-8
[195, 169]
>>> 4 * 10**12 / 2**40               # a "4 TB" disk in TiB
3.637978807091713
>>> 0.1 + 0.2                        # floating point rounding
0.30000000000000004
```

**What to notice:**
- `0b` and `0x` are prefixes that mark binary and hex. Python drops leading zeros, so `bin(77)` shows seven digits rather than eight.
- `é` is two bytes in UTF-8 (195, 169). If a program wrongly reads those two bytes as two separate characters, you get `Ã©`: the "mojibake" mentioned in the introduction.
- `2**40` means 2 to the power 40, which is 1 TiB in bytes.

**Common errors:** `NameError: name 'python3' is not defined` means you typed `python3` *inside* Python; leave with `exit()` first. `'python3' is not recognized` on Windows means Python isn't installed or you should use `py`. `ValueError: invalid literal for int() with base 2` means the string you converted contains a digit other than 0 or 1.

## 8. Hands-on lab

The full lab is in [`../labs/LAB01_Measure_The_Size_Of_Real_Data/README.md`](../labs/LAB01_Measure_The_Size_Of_Real_Data/README.md). Summary:

- **Objective:** predict the size of real files from what you now know, measure them, and explain every difference.
- **Environment and cost:** your own computer; free; about 30 minutes.
- **You will:** create a 1,000-character text file, a screenshot and a short voice recording; predict their sizes; compare with the sizes your operating system reports (including "size on disk"); convert your disk's capacity between GB and GiB.
- **Validation:** a completed table of predictions vs measurements with an explanation for each difference, checked against the criteria in the lab.

**Browser practice:** the DRILL-NUMBERS exercises on this lesson's page let you practise binary, hex and unit conversions with instant feedback. They need no installation.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| "My 1 TB disk only shows 931 GB" | The OS shows binary units (GiB) labelled as GB | Convert: 10¹² / 2³⁰ ≈ 931. Nothing is wrong |
| Download "should take 10 seconds" but takes 80 | Confused megabits per second (Mbps) with megabytes per second (MB/s) | Divide the Mbps figure by 8 to get MB/s |
| A 1,000-character text file shows "4 KB on disk" | Filesystems allocate space in blocks (often 4 KiB); "size" and "size on disk" differ | Read the **size** for content length; "size on disk" includes unused space in the last block (C01-L07) |
| A 1,000-character file is 1,001 or 1,002 bytes | The editor added a line ending: one byte (LF) on macOS/Linux, two (CR LF) on Windows | Expected; C01-L13 covers line endings |
| A file with accented letters is larger than its character count | UTF-8 uses 2-4 bytes for non-ASCII characters | Expected; count bytes, not characters, when sizing |
| Text shows `Ã©` or `â€™` | Bytes written in UTF-8 were read with a different encoding | Re-open with UTF-8 encoding; covered properly in C01-L13 |
| Binary conversion off by a large amount | Positions counted from the wrong end | The rightmost bit is worth 1; values double towards the left |

**Production habits to start now:** always write the unit next to a number; say whether you mean bits or bytes; when two numbers disagree by about 7% (giga) or 10% (tera), suspect units before suspecting a fault.

## 10. Best practices

- **Estimate before you measure.** Experienced engineers sanity-check sizes and rates in their head ("50 lines a second × 200 bytes is 10 KB a second, about 0.9 GB a day") before trusting a dashboard or buying hardware.
- **Use unambiguous units in anything you write.** Use GiB/MiB in configuration and documentation when you mean powers of two. Many tools you will use later (for example Kubernetes memory settings, `Mi` and `Gi`) use the binary suffixes deliberately.
- **Keep bits for networks and bytes for storage**, and convert explicitly when you mix them.
- **Assume UTF-8** for text unless you have a reason not to, and say so explicitly when exchanging files.
- **Remember compression changes everything.** Raw size tells you the worst case; real files are usually smaller, and already-compressed files (JPEG, MP3, ZIP) barely compress further.

## 11. Knowledge check

1. **(Multiple choice)** How many different values can one byte represent?
   a) 8 b) 16 c) 255 d) 256
2. **(Multiple choice)** Your internet plan is 200 Mbps. What is the best possible download speed in megabytes per second?
   a) 200 MB/s b) 25 MB/s c) 1,600 MB/s d) 20 MB/s
3. **(Calculation)** Convert 172 to binary and to hexadecimal.
4. **(Conceptual)** Explain in two sentences why a new "2 TB" disk appears as about 1.82 TB in Windows.
5. **(Calculation)** Estimate the uncompressed size of a 1280 × 720 colour image with 3 bytes per pixel. Give the answer in MB (decimal).
6. **(Scenario)** A colleague says: "The CPU understands our Python program." Explain what is inaccurate about that and what actually happens, using the stored-program idea.
7. **(Scenario)** A service writes 120 log lines per second, each about 150 bytes. Roughly how much log data is produced per day, in GB?
8. **(Practical)** You open a text file a colleague sent and see `cafÃ©` instead of `café`. What has most likely happened?

Answers with explanations: [`../exercises/L01_answers.md`](../exercises/L01_answers.md)

## 12. Practical assignment

**Storage estimate for a photo-backup service.** A small company wants to back up phone photos for its 40 employees. Each employee takes about 15 photos a day; each photo is 4032 × 3024 pixels and is stored as a JPEG of about 3 MB (decimal). Backups are kept for one year.

**Requirements:**
1. Calculate the uncompressed size of one photo (3 bytes per pixel) and the compression ratio achieved by the 3 MB JPEG.
2. Calculate the total storage needed for one year of photos in GB (decimal) and in GiB.
3. The company plans to buy one "4 TB" disk. State, with working, whether it is enough, and how many days it would last.
4. Write a three-sentence recommendation to a non-technical manager, using correct units.

**Acceptance criteria:**
- Every number has a unit, and decimal and binary units are labelled correctly.
- The yearly total is within 5% of the reference answer.
- The disk conclusion is consistent with your calculation.
- The recommendation contains no jargon a manager would need explained, or explains it.

Hints (open only after a real attempt): [`../exercises/L01_hints.md`](../exercises/L01_hints.md) · Reference solution (open last): [`../exercises/L01_solution.md`](../exercises/L01_solution.md)

## 13. Lesson summary

- Every computer does input, processing, storage and output, usually in a loop.
- A **bit** is 0 or 1; a **byte** is 8 bits and can hold 256 values (0-255).
- Binary positions double from right to left (1, 2, 4 ... 128); hexadecimal writes each byte as two digits (0x00-0xFF).
- **kB/MB/GB** are powers of 1,000; **KiB/MiB/GiB** are powers of 1,024. The gap explains "missing" disk space.
- Network speeds are usually in **bits** per second; divide by 8 for bytes.
- Text, images and sound are numbers: character codes (ASCII/UTF-8), pixel colour values and audio samples. Compression makes files smaller.
- Instructions are stored as numbers too (the stored-program idea), and the CPU runs them in a fetch-decode-execute loop driven by a clock.

## 14. Further learning

Optional. Our lesson is complete without these.

- [Crash Course Computer Science](https://www.youtube.com/playlist?list=PL8dPuuaLjXtNlUrzyH5r6jN9ulIgZBpdo) (PBS Digital Studios): short videos on binary, representing data and how CPUs execute instructions.
- [CS50x: Introduction to Computer Science](https://cs50.harvard.edu/x/) (Harvard University): Week 0 covers representation of data in more depth.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): useful from the next lessons on, when you start using the terminal.
