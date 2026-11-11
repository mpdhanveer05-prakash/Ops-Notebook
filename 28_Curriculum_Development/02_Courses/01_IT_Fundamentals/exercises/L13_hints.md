# C01-L13 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: classification</summary>

Ask of each item: "does every record have the same fixed fields?" (structured), "are there labelled fields that may vary or nest?" (semi-structured), "is the meaning in pixels, sound or free sentences?" (unstructured). Logs are a common trick question: JSON log lines are semi-structured; plain free-text log lines are closer to unstructured.
</details>

<details><summary>Hint 2: choosing formats</summary>

The menu is a flat list where every item has the same fields: think about which format is smallest and opens directly in a spreadsheet. An order can contain several items, each with a quantity and extras: which formats can nest a list inside a record without inventing extra files?
</details>

<details><summary>Hint 3: rules that can be tested</summary>

"Use UTF-8" is testable (`iconv -f UTF-8 -t UTF-8 file > /dev/null`). "Use sensible dates" is not. Write rules as facts a command can check: the exact encoding name, "no BOM", "LF only, no CR bytes", "prices as integer cents", "times as `YYYY-MM-DDThh:mm:ssZ` in UTC". For CSV, state the separator and that fields containing the separator or a double quote are wrapped in double quotes.
</details>

<details><summary>Hint 4: acceptance checks</summary>

Think about which command would have caught each of the trial's failures: one for the encoding, one for the line endings, one for the broken field count (`awk -F, ...` counting fields) or for JSON syntax (`python3 -m json.tool`). Say what output means "pass" for each.
</details>

<details><summary>Hint 5: the size estimate</summary>

Orders per day × bytes per order = bytes per day. Multiply by 365 for a year. Convert to MB by dividing by 1,000,000 once, at the end. Divide the yearly figure by 8 for the compressed size.
</details>

<details><summary>Hint 6: privacy</summary>

Look at the order record you designed: which fields identify a person (a name for the cup, a phone number for the courier, a delivery address)? Then name one protection for the file while it travels (for example an HTTPS or SFTP transfer) and one while it sits on disk (encrypted storage), and pick a retention period you can justify in one line.
</details>
