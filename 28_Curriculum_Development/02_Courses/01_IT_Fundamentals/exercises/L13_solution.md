# C01-L13 Practical assignment: reference solution

Open only after you have a complete answer of your own. This is one good answer; others can meet the acceptance criteria too.

## exchange-spec.md (example)

### 1. Classification

| Item | Kind | Reason |
|---|---|---|
| Menu | Structured | Every item has the same fixed fields (ID, name, category, price, available) |
| Hourly order file | Semi-structured | Each order has labelled fields and a nested, variable-length list of items and extras |
| Drink photos | Unstructured | The meaning is in pixels, not in labelled fields |
| Free-text complaints | Unstructured | Sentences written by people, with no field layout |
| Cancellation webhook (JSON) | Semi-structured | Labelled JSON fields; optional fields such as a reason may be present or not |
| Service logs | Semi-structured (JSON lines) | Each line has labelled fields, but different events carry different fields. Plain free-text log lines would be closer to unstructured |

### 2. Formats

- **Nightly menu: CSV.** The menu is flat and every row has the same five columns, so CSV is the smallest format and opens directly in spreadsheets on both sides. Example (header plus one record, 5 fields each):

```text
item_id,name,category,price_cents,available
6,Café au lait,coffee,320,yes
```

- **Hourly orders: JSON Lines (one JSON object per line).** An order contains a list of items, each with its own quantity and extras, which CSV cannot nest. One object per line keeps files easy to append and to process line by line. Example record (shown pretty-printed here; in the file it is on one line). It passes `python3 -m json.tool`:

```json
{
  "order_id": "DP-20261112-000417",
  "shop_id": 12,
  "placed_at": "2026-11-12T08:41:07Z",
  "customer_first_name": "Asha",
  "courier_phone_last4": "0193",
  "items": [
    {"item_id": 6, "quantity": 2, "extras": ["oat milk"]},
    {"item_id": 16, "quantity": 1, "extras": []}
  ],
  "total_cents": 860
}
```

(2 × 320 for the Café au lait + 220 for the Croissant = 860.)

### 3. Encoding and format rules

1. Encoding: **UTF-8, without a BOM.**
2. Line endings: **LF only**; files contain no CR (0x0D) bytes. The last line ends with LF.
3. CSV: comma separator; first line is the header shown above; a field containing a comma or a double quote is wrapped in double quotes, and a double quote inside it is doubled (`""`).
4. Numbers: digits only, no thousands separators. Money: **integer cents** (`320`, never `3.20` or `3,20`).
5. Date-times: **ISO 8601 in UTC**, `YYYY-MM-DDThh:mm:ssZ`, for example `2026-11-12T08:41:07Z`.
6. File names: `menu-YYYY-MM-DD.csv` and `orders-YYYY-MM-DDThh.jsonl`.

### 4. Acceptance checks (Ubuntu 24.04, run before every import)

| Command | Passing result | Would have caught |
|---|---|---|
| `iconv -f UTF-8 -t UTF-8 FILE > /dev/null && echo utf8-ok` | prints `utf8-ok` | The Windows-1252 file |
| `grep -cU $'\r' FILE` | prints `0` | The CRLF file |
| `head -c 3 FILE \| hexdump -C` | first bytes are not `ef bb bf` | A BOM |
| `awk -F, 'NF != 5' menu-*.csv \| wc -l` | prints `0` (every menu row has 5 fields) | The `3,20` price that split a field |
| `while read -r line; do printf '%s' "$line" \| python3 -m json.tool > /dev/null \|\| echo BAD; done < orders-*.jsonl` | prints nothing | Any broken JSON line |

### 5. Size estimate

- Per day: 3,000 orders × 250 bytes = 750,000 bytes = **0.75 MB/day**.
- Per year: 750,000 × 365 = 273,750,000 bytes ≈ **273.75 MB/year** (decimal).
- After gzip at 8:1: 273.75 ÷ 8 ≈ **34.2 MB/year**.

Conclusion: storage is not the concern; correctness and privacy are.

### 6. Protection and privacy

- **Personal data fields:** `customer_first_name`, `courier_phone_last4` (and any delivery address or full phone number if the partner later adds them). The spec allows no email addresses or full phone numbers in the order file.
- **In transit:** files are exchanged only over an encrypted channel (SFTP or HTTPS upload), never by plain email.
- **At rest:** both sides store the files on encrypted storage with access limited to the integration service and its operators.
- **Retention:** order files are deleted 90 days after import; the imported orders in the database are the record of business, so the raw files are only needed to investigate import problems.

## Marking notes

- Accept JSON (an array per file, or one object per line) or XML for the orders if the reason refers to nesting. CSV for orders is acceptable only if the learner explains how multiple items per order are represented (for example one row per order line with a repeated order ID).
- Size: accept 0.7-0.8 MB/day, 260-290 MB/year and 32-36 MB compressed. Binary units (MiB) are acceptable if labelled.
- Rules that cannot be tested ("use a normal date format") fail criterion 3.
- Each acceptance check must be a real command; `file` alone is weak evidence but acceptable as one of the three if the other two are definitive.
