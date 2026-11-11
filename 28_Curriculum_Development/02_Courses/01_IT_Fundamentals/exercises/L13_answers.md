# C01-L13 Knowledge check: answers

1. **b) unstructured, semi-structured, structured.** Photos have a file format but no labelled fields a program can query. The JSON order request has labelled, possibly nested fields that can vary between orders. The orders table has fixed, typed columns that are the same for every row.

2. **b) 6.** `C`, `r`, `m` and `e` are ASCII and take one byte each in UTF-8; `è` (U+00E8) takes two bytes (`c3 a8`). 4 + 2 = 6 bytes for 5 characters.

3. **Unicode is the character set; UTF-8 is one way of storing it.** Unicode gives every character a number (a code point such as U+00E9 for `é`). UTF-8 is an encoding that turns those numbers into 1-4 bytes each, using exactly one byte, identical to ASCII, for the first 128 code points.

4. **(a) CSV:** the data is flat (every order row has the same columns), there are millions of rows so repeating key names would waste space, and spreadsheets open CSV directly. **(b) JSON:** an order with a list of extras is nested, JSON has types and nesting, and it is the normal format for API bodies. **(c) YAML:** people edit it by hand, it supports comments, and deployment tools commonly expect it. (Other answers are acceptable if the reason matches the shape of the data and who reads it; for example JSON for (c) loses comments, which the question asked for.)

5. **It was double-encoded.** The original UTF-8 bytes `c3 a9` (`é`) were once decoded as Windows-1252, giving the two characters `Ã` and `©`, and that wrong text was saved again as UTF-8: `Ã` is `c3 83` and `©` is `c2 a9`. The file is now *valid* UTF-8 that really says "CafÃ©", so a conversion "to UTF-8" changes nothing (or makes it worse if you convert from Windows-1252 again). The fix reverses the wrong step: decode as UTF-8 and encode back to Windows-1252, `iconv -f UTF-8 -t WINDOWS-1252 in > out`, which turns `c3 83 c2 a9` back into `c3 a9`. Test it on a copy.

6. **CRLF line endings.** Confirm with `head -n 3 menu.csv | cat -A` (or `hexdump -C menu.csv | head`). Expected: each line ends `^M$` (or the bytes `0d 0a`). Each line actually ends in `yes\r`, so `,yes$` never matches. Fix with `sed -i 's/\r$//' menu.csv` (or `dos2unix` if installed), then `grep -c ',yes$' menu.csv` returns the real count.

7. **CR-only line endings.** `wc -l` counts LF bytes, and the file has none: every line ends with a CR (0x0D), so Linux tools see one 75-byte line. Confirm with `od -c specials.csv` or `cat -A specials.csv` (you will see `^M` between rows and no `$`). Fix: `tr '\r' '\n' < specials.csv > specials.tmp && mv specials.tmp specials.csv`.

8. **About 17.3 GB per day, about 1.7 GB after compression.** 500 × 400 × 86,400 = 17,280,000,000 bytes = 17.28 GB (decimal). ÷ 10 ≈ 1.73 GB stored. (Remember that network transfer and many log platforms' ingestion charges use the uncompressed figure.)

9. **At rest:** a laptop with a copy of the Brewbase orders database is stolen from a car; with full-disk encryption (LUKS, BitLocker, FileVault) the thief cannot read the disk without the key. Equally: a backup file copied from misconfigured storage. **In transit:** a customer orders over public Wi-Fi in a shop; TLS (HTTPS) stops someone on the same network reading or altering the order and the login details. Equally: traffic between `orders-api` and PostgreSQL.

10. **Problems (any two):** customer emails are personal data copied to a place with weaker protection (a laptop can be lost or stolen); the copy is outside the retention and deletion rules, so a customer's deletion request would miss it; more people can now see data they do not need; the transfer itself may not be encrypted. **Safer alternatives (any one):** use a generated or anonymised data set with fake emails; mask or remove the personal columns before export; run the report against a properly secured non-production copy that is already anonymised; test with a small synthetic sample.
