# C01-L01 Knowledge check: answers

1. **d) 256.** 8 bits give 2⁸ = 256 patterns, numbered 0 to 255. 255 (option c) is the *largest value*, not the number of values.

2. **b) 25 MB/s.** Network speeds are in megabits per second; 200 ÷ 8 = 25 megabytes per second. Real downloads are a little slower because of protocol overhead.

3. **172 = 10101100 in binary = 0xAC in hex.** 128 fits (44 left) → 1; 64 no → 0; 32 fits (12 left) → 1; 16 no → 0; 8 fits (4 left) → 1; 4 fits (0 left) → 1; 2 no → 0; 1 no → 0. Split into nibbles: 1010 = A (10), 1100 = C (12).

4. **The manufacturer counts decimal terabytes; Windows counts binary units.** 2 × 10¹² bytes ÷ 2⁴⁰ bytes per TiB ≈ 1.82 TiB, which Windows labels "1.82 TB". No space is missing.

5. **About 2.76 MB.** 1280 × 720 × 3 = 2,764,800 bytes.

6. **The CPU only understands numeric machine instructions.** A Python program is text. Another program (the Python interpreter, itself made of machine instructions loaded into memory) reads that text and carries it out. In the stored-program design, both the interpreter's instructions and your program's text sit in memory as numbers; the CPU fetches, decodes and executes the interpreter's instructions, not the Python source directly.

7. **About 1.56 GB per day.** 120 lines/s × 150 bytes × 86,400 s/day = 1,555,200,000 bytes ≈ 1.56 GB (decimal), about 1.45 GiB.

8. **An encoding mismatch.** The file was saved as UTF-8, where `é` is two bytes (0xC3 0xA9). The program opening it decoded the bytes with a single-byte encoding such as Latin-1 or Windows-1252, which shows 0xC3 as `Ã` and 0xA9 as `©`. Re-open the file as UTF-8. (C01-L13 covers this in depth.)
