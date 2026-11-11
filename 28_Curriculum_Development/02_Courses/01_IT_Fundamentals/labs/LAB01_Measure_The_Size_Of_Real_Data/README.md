# C01-LAB01 Measure the size of real data

> Lesson: [C01-L01 What a computer does with data and instructions](../../lessons/L01_What_A_Computer_Does_With_Data_And_Instructions.md) · Tier: `local` · Cost: free · About 30 minutes · Status: draft

## Objective

Predict the size of three real files from what you learned about bits, bytes and representations, then measure them and explain every difference. Finish by converting your own disk's capacity between GB and GiB.

## Environment and cost

Your own Windows, macOS or Linux computer. Nothing to install and no cost.

## Prerequisites

Lesson C01-L01 sections 4.2-4.6. You need to be able to open your file manager, a text editor and a calculator.

## Tools

| Need | Windows 11 | macOS | Linux (desktop) |
|---|---|---|---|
| Plain-text editor | Notepad | TextEdit (Format → Make Plain Text) | gedit / Text Editor |
| Screenshot | Snipping Tool (Win+Shift+S, then save) | Shift+Cmd+3 | Print Screen key |
| Voice recording | Sound Recorder | Voice Memos or QuickTime Player | GNOME Sound Recorder or any recorder |
| File size | File Explorer → right-click → Properties | Finder → Get Info | Files → right-click → Properties |

## Steps

Copy this table into a note or spreadsheet; you will fill it in as you go.

| File | Your prediction (bytes) | Measured size (bytes) | Size on disk, if shown | Explanation of the difference |
|---|---|---|---|---|
| text-1000.txt | | | | |
| screenshot | | | | |
| recording (≈10 s) | | | | |

### Step 1: a text file of exactly 1,000 characters

1. Open your plain-text editor.
2. Type (or paste) exactly 1,000 characters using only unaccented English letters, digits and spaces, with no line breaks. A quick way: type `0123456789` once, copy it, and paste it until the editor's status bar (or a character-count website you trust) shows 1,000 characters.
3. **Predict** the file size in bytes and write it in the table *before* saving.
4. Save as `text-1000.txt` in a new folder called `c01-lab01`.
5. Open the file's properties and record **Size** (in bytes; Windows shows it in brackets) and, if shown, **Size on disk**.

**Expected:** a size of 1,000 bytes, or 1,001-1,002 if your editor added a line ending. Size on disk is often 4,096 bytes (4 KiB), or 0 on Windows for very small files stored inside the filesystem's index.

**Why:** each ASCII character is one byte in UTF-8. Size on disk is rounded up to the filesystem's allocation unit (C01-L07).

### Step 2: add one accented character

1. Replace one `0` with `é` and save again.
2. **Predict** the new size, then measure it.

**Expected:** one byte more than before (1,001 if there was no line ending). `é` takes two bytes in UTF-8. If the size did not change, your editor saved in a single-byte encoding such as Windows-1252: note it, it is exactly the kind of difference C01-L13 explains.

### Step 3: a screenshot

1. Take a screenshot of your whole screen and save it into `c01-lab01`.
2. Find your screen resolution (Windows: Settings → System → Display; macOS: System Settings → Displays; Linux: Settings → Displays).
3. **Predict** the uncompressed size: width × height × 3 bytes.
4. Measure the saved file and record the format (PNG or JPEG).
5. Calculate the compression ratio: uncompressed ÷ measured.

**Expected:** the file is several times smaller than your prediction. Screenshots of mostly flat colours (text, windows) compress very well as PNG; a screenshot of a detailed photo compresses less.

### Step 4: a 10-second voice recording

1. Record about 10 seconds of speech and save it into `c01-lab01`.
2. **Predict** the uncompressed size using CD quality: 176,400 bytes per second × 10 s ≈ 1.76 MB.
3. Measure the file and note its format (for example M4A/AAC, WAV, Opus).
4. Calculate the compression ratio.

**Expected:** compressed formats (M4A, Opus, MP3) are roughly 10 times smaller than the prediction or more, because voice recorders often use mono and lower sample rates as well as compression. A WAV file is close to uncompressed; if yours is WAV, compare its sample rate and channels (in Properties/Get Info) with the CD-quality assumption.

### Step 5: your disk in GB and GiB

1. Open your system's storage view (Windows: Settings → System → Storage, or File Explorer → This PC → right-click the drive → Properties; macOS: About This Mac → Storage or Disk Utility; Linux: Disks or `df -H` and `df -h` in a terminal).
2. Record the total capacity exactly as shown, with its unit label.
3. Convert it: if the figure is decimal GB, divide bytes by 1,073,741,824 to get GiB; if it is binary, multiply GiB by 1.074 to get GB.
4. Write one sentence explaining which unit your operating system really uses.

## Validation

Your lab is complete when:

- [ ] All three files have a prediction, a measured size in bytes and a written explanation of the difference.
- [ ] Step 2 shows that one accented character changed the size by one byte (or you explained why it did not).
- [ ] Both compression ratios are calculated.
- [ ] Your disk capacity is given in both GB and GiB, and you state which unit your OS displays.

This lab is checked by you against the list above (it uses your desktop's own tools, so it cannot be checked automatically). Compare your explanations with the lesson's troubleshooting table.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Text file is about 2,000 bytes | Saved as UTF-16 (some editors' "Unicode" option) | Save again choosing UTF-8 |
| TextEdit saved an `.rtf` file | TextEdit was in rich-text mode | Format → Make Plain Text, then save as `.txt` |
| Size shows "1 KB" but not bytes | The view rounds | Use Properties/Get Info, which shows exact bytes |
| Screenshot went to the clipboard, not a file | Some shortcuts copy only | Paste into Paint/Preview and save, or use the save option in the screenshot tool |

## Cleanup

Delete the `c01-lab01` folder when you have recorded your results (keep your table for your portfolio notes).

## Stretch goals

- Save the same screenshot as both PNG and JPEG and compare sizes and visible quality.
- Zip the `c01-lab01` folder. Which files got smaller, and which hardly changed? Why?
