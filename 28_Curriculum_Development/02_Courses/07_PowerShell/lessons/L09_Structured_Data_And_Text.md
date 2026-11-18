---
id: C07-L09
course: C07
module: C07-M3
title: Structured data and text
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C07-L08]
environment: local
cost: "Free. No accounts and no paid services."
tools: ["Windows PowerShell 5.1 or PowerShell 7", "A text editor (Visual Studio Code with the PowerShell extension recommended)", "powershell-yaml module (optional, from the PowerShell Gallery)"]
diagrams: []
labs: [C07-LAB09]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Structured data and text

## 1. Lesson introduction

On Thursday morning the Brewbase warehouse lead says the stock counts are wrong. The warehouse spreadsheet exports a CSV file. The orders-api can dump its view of stock as JSON. A supplier sends delivery notices as XML. The API log records every failed reservation as one line of text. Four sources, four formats, and one question: where do they disagree, and why?

Most real automation looks like this. The hard part is rarely the cmdlet that does the work; it is getting information out of a file or a program's output and into a shape you can compare, filter and report on. PowerShell is built for this because it works with objects. If you turn each format into objects once, everything from L02 (`Where-Object`, `Sort-Object`, `Group-Object`) works on all of them in the same way.

This lesson teaches the conversions: CSV, JSON and XML to objects and back, YAML through a community module, and free text through regular expressions and `-split`. It covers the traps that waste afternoons: CSV values that are all strings, JSON that is silently cut off, XML that behaves like an object but is not quite one. It ends with comparing two sets of objects and producing an HTML report.

**The problem this lesson solves:** data arrives in many formats and as raw text, and a script that treats it as strings gives wrong answers. Convert to typed objects first, then compare and report.

## 2. Prerequisites

- [C07-L08](L08_Error_Handling_And_Debugging.md): errors, `-ErrorAction Stop`, `try`/`catch`. Bad input data is the commonest source of errors in this lesson.
- [C07-L02](L02_Discovery_And_The_Object_Pipeline.md): `Select-Object`, `Where-Object`, `Sort-Object`, `Group-Object`, calculated properties.
- [C07-L04](L04_Variables_Types_And_Operators.md): hashtables, `[pscustomobject]`, type casts and the `-match` family of operators.
- A regex syntax refresher is in C06-L09 and C06-L14 (the Bash course); this lesson uses only basic patterns and explains each one. YAML syntax itself is taught in C06.

**Self-check:** (1) What is the difference between `[pscustomobject]@{a=1}` and a hashtable? (2) What does `'abc' -match 'b'` return and where is the matched text stored? (3) Why does `Sort-Object` on the strings `'9'`, `'100'`, `'20'` give an order you may not expect?

## 3. Learning objectives

By the end of this lesson you can:

1. Convert between CSV, JSON, XML and objects with the built-in cmdlets and avoid the JSON depth pitfall.
2. Read and write YAML with a community module and explain why it is not built in.
3. Parse semi-structured text with `-match`, named captures, `-split`, `-replace` and `Select-String`.
4. Compare two configurations and produce a readable difference report.

## 4. Conceptual explanation

### 4.1 Structured, semi-structured and unstructured

**Structured data** has a defined shape that a parser can read without guessing: CSV (rows and columns), JSON (nested objects and arrays), XML (nested elements with attributes) and YAML (JSON's human-friendly relative). **Unstructured text** has no agreed shape, such as a log line written for a person to read. Between them sits **semi-structured text**: lines with a consistent pattern, such as `key=value` pairs after a timestamp. Our reservation log is semi-structured.

The rule for this lesson is: **parse once, at the edge, into objects with typed properties; do all comparing and reporting on the objects.** If you find yourself calling `-split` or `-match` in the middle of your logic, the parsing has leaked into the wrong place.

### 4.2 CSV: Import-Csv, Export-Csv, ConvertFrom-Csv

`Import-Csv` reads a CSV file. The first line becomes the property names, and each following line becomes one `[pscustomobject]`. `ConvertFrom-Csv` does the same for CSV text that is already in a variable or coming down the pipeline, for example from a native command or a web response. `Export-Csv` and `ConvertTo-Csv` go the other way.

Three facts matter in practice.

1. **Every value is a string.** `qty_on_hand` of `40` arrives as the text `"40"`. Arithmetic with `+` may concatenate, and `Sort-Object` sorts as text, so `100` sorts before `20` and `9` sorts last. Convert with a cast such as `[int]$_.qty_on_hand`, either when you read the file or in a calculated property.
2. **Quoting is handled for you.** Brewbase has a product called `Paper cups, 12oz 50pk`; the CSV quotes it, and `Import-Csv` returns it as one value with the comma. If you use `-split ','` on the raw lines instead, you break it. Use the CSV cmdlets, not string splitting, for CSV.
3. **The delimiter and header are parameters.** `-Delimiter ';'` handles semicolon files (common where a comma is the decimal mark), and `-Header` supplies names for a file that has none.

**What changed:** In Windows PowerShell 5.1, `Export-Csv` writes a first line `#TYPE Selected.System.Management.Automation.PSCustomObject` unless you add `-NoTypeInformation`. PowerShell 7 does not write it by default, and `-NoTypeInformation` is accepted and does nothing. The safe habit for scripts that run on both is to always write `-NoTypeInformation`. Also, both versions quote every value by default; PowerShell 7 adds `-UseQuotes AsNeeded` (and `Never`) for leaner files, which 5.1 does not have.

Text encoding also differs. Windows PowerShell 5.1 writes `Export-Csv` output in ASCII by default, which damages non-ASCII characters such as the é in a supplier name; PowerShell 7 writes UTF-8 without a byte order mark. Pass `-Encoding UTF8` explicitly when the data may contain such characters.

### 4.3 JSON: ConvertFrom-Json, ConvertTo-Json

JSON is the language of web APIs and many configuration files. `ConvertFrom-Json` turns JSON text into objects: a JSON object becomes a `[pscustomobject]`, a JSON array becomes an array, and numbers and booleans become numbers and booleans. Nested objects become nested `[pscustomobject]` values you reach with dots: `$j.items[0].details.supplier.name`. `ConvertTo-Json` goes the other way.

Three traps deserve names.

**The depth truncation.** `ConvertTo-Json` only descends a limited number of levels, **default 2** in both Windows PowerShell 5.1 and PowerShell 7. Anything deeper is flattened into a string like `@{email=...}` and **no error is raised**. Windows PowerShell 5.1 does this silently; PowerShell 7 adds a warning. The cure is `-Depth` with a number as large as your data (up to 100), and a habit of testing the round trip. Section 7 shows the effect on real data.

**Single-element arrays.** When PowerShell sends a one-element array down the pipeline it unrolls it, so `ConvertTo-Json` receives the element and writes an object, not an array, which breaks consumers that expect a list. Pass the collection with `-InputObject` (`ConvertTo-Json -InputObject @($x)`) instead of piping it. Add `-Compress` when you need a single line, for example for a log entry.

**Dates and hashtables.** In Windows PowerShell 5.1 `ConvertFrom-Json` leaves an ISO date such as `2026-11-14T06:00:00Z` as a `[string]`; PowerShell 7 converts it to `[datetime]`. `ConvertFrom-Json -AsHashtable` returns hashtables instead of `[pscustomobject]` values, which is handy for keys that are not valid property names or that differ only by case; it exists only in PowerShell 6 and later, **not** in Windows PowerShell 5.1. In 5.1 you loop over `.PSObject.Properties` instead.

### 4.4 XML: the [xml] accelerator and Select-Xml

XML is older than JSON and still common in supplier feeds, Windows configuration and many enterprise tools. Casting text to `[xml]` parses it into a **document object** you navigate with dots: elements become properties, and attributes become properties too. Given a `suppliers` root, `$x.suppliers.supplier[0].name` is an attribute value, and `$x.suppliers.supplier[0].item` is the collection of that supplier's `item` elements.

Rules of thumb:

- Read files with `Get-Content -Raw` before casting; casting an array of lines can fail or join lines unexpectedly.
- **One child returns the element, several return an array.** `$x.suppliers.supplier[2].item` is a single element; `...[0].item` is a collection. Wrap in `@()` before counting.
- Everything in XML is text. `incoming="20"` is the string `"20"`; cast it.
- For searches use **XPath**, a small query language for XML. `Select-Xml -Path file.xml -XPath '//item'` returns every `item` element at any depth, and `//item[@incoming > 0]` filters on an attribute. The results are wrapped; the element is in the `.Node` property.
- To write XML, change the document in memory and call `.Save($path)`. `ConvertTo-Xml` exists but produces a generic structure and is rarely what you want.

XML names are case-sensitive and XPath is too. If `Select-Xml` returns nothing, check the case first, then namespaces: an `xmlns` attribute on the root changes how XPath must be written and needs a namespace table.

### 4.5 YAML: a community module, not a built-in

YAML is the format of Kubernetes manifests, Docker Compose files, GitHub Actions workflows and Ansible playbooks (the syntax is taught in C06). Neither Windows PowerShell 5.1 nor PowerShell 7 has a YAML cmdlet: `Get-Command ConvertFrom-Yaml` finds nothing on a clean install. JSON parsing ships with PowerShell, but YAML has a larger and more intricate specification and no parser in the .NET base library, so PowerShell leaves it to the community.

The standard choice is the **powershell-yaml** module from the PowerShell Gallery, which wraps the YamlDotNet library:

```powershell
Install-Module powershell-yaml -Scope CurrentUser
$cfg = Get-Content .\app.yml -Raw | ConvertFrom-Yaml
$cfg.services.web.ports
$cfg | ConvertTo-Yaml
```

What to expect: `ConvertFrom-Yaml` returns **hashtables** and lists (use `-Ordered` to keep key order), not `[pscustomobject]` values, so you read `$cfg['services']['web']` or `$cfg.services.web`. `-AllDocuments` reads a file with several `---` documents. `ConvertTo-Yaml` goes the other way; check the output by reading it back.

Because this is third-party code that runs with your permissions, treat the install as you would any dependency: pin the version you tested (`-RequiredVersion`), and read the module's page before trusting it (L12 and L11 cover trust in modules and secrets). A small habit that pays off: round-trip a file (`ConvertFrom-Yaml` then `ConvertTo-Yaml`) and diff it, because YAML tools can reformat comments and quoting, and a value such as `no` or `1.10` can change type depending on the parser's rules. When a file is machine-written and must be exact, quote strings explicitly.

### 4.6 Text parsing with regular expressions

When no parser exists, you build one from text tools. PowerShell has five, from simplest to most powerful.

| Tool | Use it for | Returns |
|---|---|---|
| `-split` | cutting a line at a separator or pattern | an array of strings |
| `-replace` | changing text, including with captured groups | a string |
| `-match` / `-notmatch` | testing one string and capturing parts | `$true`/`$false`, captures in `$Matches` |
| `[regex]::Matches()` | **all** matches in a text, not just the first | a collection of `Match` objects |
| `Select-String` | searching files or text, like `grep` | `MatchInfo` objects with file, line number and `.Matches` |

**`-match` and `$Matches`.** `-match` stops at the first match in a string and stores what it found in the automatic hashtable `$Matches`: key `0` is the whole match, and each capture group adds a key. With a **named group** `(?<name>pattern)` the key is the name, which makes the code readable: `$Matches.order` instead of `$Matches[1]`. All captured values are strings; cast numbers yourself. Important: when the left side of `-match` is an **array**, `-match` acts as a filter that returns the matching elements, and `$Matches` is not set. Use it on one string at a time inside a loop.

**Case.** `-match`, `-split` and `-replace` ignore case by default. Use `-cmatch`, `-csplit`, `-creplace` for case-sensitive matching.

**`-split`** takes a regular expression, not a literal string, so `'a.b' -split '.'` returns empty strings because `.` means "any character"; use `'\.'` or `[regex]::Escape('.')`. `-split '\s+'` splits on runs of whitespace. A second argument limits the number of parts: `'key=a=b' -split '=', 2` gives `key` and `a=b`.

**`-replace`** also takes a regular expression, and its replacement can refer to captured groups with `$1`, `$2` or `${name}`. Put the replacement in **single quotes** so PowerShell does not try to expand `$1` as a variable: `'2026-11-14' -replace '(\d+)-(\d+)-(\d+)', '$3/$2/$1'`.

**`[regex]::Matches($text, $pattern)`** returns every match in a multi-line text. Each item has `.Value` and `.Groups['name'].Value`. Use it when one string holds many hits, such as a whole file read with `-Raw`.

**`Select-String`** reads files or piped strings and returns objects with `.Line`, `.LineNumber`, `.Filename` and `.Matches`. `-Pattern` is a regex (use `-SimpleMatch` for literal text), `-NotMatch` inverts, and `-Context 2,2` includes surrounding lines. It is the right choice when you want to find lines first and parse second.

**Anchors and greed.** `^` and `$` anchor to the start and end of the line, `\S+` means "one or more non-whitespace characters", `\d+` digits, `\s+` whitespace. `.*` is **greedy** and swallows as much as it can; prefer a specific class such as `\S+` or `[^"]+`. A pattern that is too loose matches lines you did not mean, so anchor it on a distinctive word (for example `WARN\s+reservation failed`) and **count** the matches against a number you know.

For syntax beyond these basics, test patterns interactively at regex101.com (set the flavour to .NET) before putting them in a script. A refresher on regex syntax is in C06.

### 4.7 Native command output

Many tools were written for people, not scripts. Before parsing human text, look for a machine-readable switch: `tasklist /fo csv`, `docker ps --format '{{json .}}'`, `kubectl get pods -o json`, `az ... --output json`, `git log --pretty=format:...`. A tool that offers CSV or JSON lets you use `ConvertFrom-Csv` or `ConvertFrom-Json` and skip regular expressions entirely.

When there is no such switch:

- Output arrives as an **array of strings, one per line**. Filter with `Select-String` or `Where-Object`, then split or capture each line into a `[pscustomobject]`.
- For `key=value` lines, `ConvertFrom-StringData` turns a here-string into a hashtable.
- Do not use `ConvertFrom-String`. It guesses the layout from examples, exists only in Windows PowerShell 5.1 and is not in PowerShell 7.
- Beware of **locale and version**: column headings and messages change with the language of the operating system and the tool's version. A script that parses English `ipconfig` text breaks on a German machine. Record in a comment which output you parsed, and prefer cmdlets (`Get-NetIPAddress`) where they exist.
- Check `$LASTEXITCODE` before parsing (L08). Parsing the error text of a failed command produces nonsense that looks like data.

### 4.8 Comparing, grouping and reporting

Once data is objects, three cmdlets turn it into answers.

**`Compare-Object`** compares two collections. `Compare-Object $a $b -Property Sku, Qty` reports each object that appears in only one side, with a `SideIndicator`: `<=` means "only in the reference (first) set" and `=>` means "only in the difference (second) set". Because `-Property Sku, Qty` compares the pair, a SKU whose quantity differs appears **twice**, once per side, while a SKU present on one side only appears once. Compare by `Sku` alone to find presence differences, then join on SKU in a hashtable to compare quantities. Two options are worth knowing: `-IncludeEqual` also lists matches (`==`), and `-PassThru` returns the original objects with the indicator added as a property instead of a wrapper. Without `-Property`, it compares whole objects by their string form, which is rarely what you want.

For **configurations** (two JSON or YAML files, or the same server before and after), flatten each to path/value pairs, then compare those. A recursive function that walks the object and emits `database.port = 5432` style rows gives you a difference report that reads like a change list. Section 7 shows a small one.

**`Group-Object`** counts and groups: `Group-Object Sku` returns objects with `Count`, `Name` and `Group`. It is the quickest way to get "failures by SKU" or "servers by supplier".

**`ConvertTo-Html`** produces HTML. `-Fragment` returns just a `<table>`, so you can build a page from several fragments with `-PreContent` headings; without it you get a full page. Add a style block through `-Head`. It encodes values as HTML, so a value such as `<b>` shows as text instead of being interpreted. For a report to a person it is enough; for a dashboard use something built for it.

## 5. Architecture and working principles

### 5.1 Parse at the edge, work on objects, write at the edge

All the lesson's tools fit one shape.

1. **Read** each source with the parser that matches its format: `Import-Csv`, `ConvertFrom-Json`, `Select-Xml`, `ConvertFrom-Yaml`, or a regex for text.
2. **Normalise** into plain `[pscustomobject]` rows with the same property names and the right types (`[int]`, `[datetime]`). This is the one place where format quirks are handled: CSV strings cast to numbers, the API quantity computed as `available + reserved`, log timestamps parsed to `[datetime]`.
3. **Combine** the normalised sets with a hashtable index by key (SKU) and `Compare-Object` or a loop over the union of keys. Hashtable lookups are much faster than filtering an array for every row, which matters beyond a few thousand rows.
4. **Report** by writing objects out again: `Export-Csv` for spreadsheet users, `ConvertTo-Json -Depth` for machines, `ConvertTo-Html` for people.

Two principles keep this robust. **Never trust the shape of input**: a missing property is `$null` under normal rules and an error under `Set-StrictMode`, so decide which you want and test for the property explicitly when it is optional. **Keep the formats lossless where it matters**: if you pass data to another program as JSON, test that deep values survive.

### 5.2 Why the types matter

The same value behaves differently in three types.

```text
'100' -lt '20'    True    (both strings: '1' sorts before '2')
100   -lt 20      False   (both numbers)
'100' -lt 20      True    (left is a string, so 20 becomes '20' and the strings are compared)
20    -lt '100'   True    (left is a number, so '100' becomes 100 and the numbers are compared)
```

The last two lines show that PowerShell converts the **right** operand to the type of the **left** operand, so swapping the operands changes the result when types are mixed. Casting every number you read to `[int]` or `[double]` at the edge removes the question.

## 6. Real-world engineering examples

**Stock reconciliation.** This lesson's lab. Warehouse CSV, API JSON and supplier XML are normalised to `Sku`/`Qty` rows and compared; the mismatch list goes to the warehouse team as CSV and as an HTML page. The most useful single finding is usually that one side counts reserved stock and the other does not (the `BEAN-KEN-500G` row in the lab).

**Log triage.** A support engineer receives a 40,000-line log and needs the 600 failed reservations by SKU. `Select-String` finds the WARN lines, a named-capture pattern turns each into an object, and `Group-Object Sku | Sort-Object Count -Descending` produces the ranking in a few lines. The same objects exported to CSV go straight into a spreadsheet.

**Configuration drift.** A team keeps `settings.json` per environment. A script loads two, flattens them to path/value pairs, and reports every difference, so a reviewer sees "staging has `cache.ttl = 60`, production has `300`" instead of reading two files by eye. Passwords and tokens are excluded or masked before the report is saved (L11).

**Inventory feeds from vendors.** A supplier changes their XML export from attributes to child elements without telling anyone. The script's normalise step is the only place that changes; the rest keeps working because it depends on the objects and not on the file. That is the benefit of parsing at the edge.

## 7. Technical demonstration

All outputs below come from Windows PowerShell 5.1.26100 on Windows 11. They were not run on PowerShell 7, and where 7 differs the text says so. To follow along, run the lab's `setup.ps1` (section 8) and work in the data folder:

```powershell
cd $env:TEMP\c07-lab09\data
```

### 7.1 CSV: strings, casts and quoting

```powershell
$stock = Import-Csv .\stock.csv
$stock[0] | Format-List
$stock[0].qty_on_hand.GetType().Name
($stock | Measure-Object qty_on_hand -Sum).Sum
$stock[5].name
```

```text
sku         : BEAN-ETH-1KG
name        : Ethiopia Yirgacheffe 1kg
qty_on_hand : 40
location    : A1
String
265
Paper cups, 12oz 50pk
```

`qty_on_hand` is a `String`, yet `Measure-Object` summed it (265): that cmdlet converts for you, but `Sort-Object` and `-gt` do not. The next block shows the sorting trap on a tiny CSV held in a variable, and the cure:

```powershell
"n`n9`n100`n20" | ConvertFrom-Csv | Sort-Object n | ForEach-Object n
"n`n9`n100`n20" | ConvertFrom-Csv | Sort-Object { [int]$_.n } | ForEach-Object n
```

```text
100
20
9
9
20
100
```

The first order is the text order. The second sorts by a script block that casts to `[int]`. Export shows the `#TYPE` line that 5.1 writes by default:

```powershell
$stock | Select-Object -First 2 sku, qty_on_hand | Export-Csv .\out.csv
Get-Content .\out.csv
$stock | Select-Object -First 2 sku, qty_on_hand | Export-Csv .\out.csv -NoTypeInformation
Get-Content .\out.csv
```

```text
#TYPE Selected.System.Management.Automation.PSCustomObject
"sku","qty_on_hand"
"BEAN-ETH-1KG","40"
"BEAN-COL-1KG","25"
"sku","qty_on_hand"
"BEAN-ETH-1KG","40"
"BEAN-COL-1KG","25"
```

Delete `out.csv` afterwards. A header can be supplied for headerless text:

```powershell
"1,2" | ConvertFrom-Csv -Header x, y | Format-List
```

```text
x : 1
y : 2
```

### 7.2 JSON: reading, and the depth trap

```powershell
$j = Get-Content .\api.json -Raw | ConvertFrom-Json
$j.items.Count
$j.items[0].details.supplier.contact.email
$j.generated.GetType().Name
```

```text
8
orders@highland.example
String
```

`generated` is a `String` in 5.1; PowerShell 7 returns `DateTime`. Now convert the first item back to JSON with the default depth, then with enough depth:

```powershell
$j.items[0] | ConvertTo-Json
$j.items[0] | ConvertTo-Json -Depth 5 -Compress
```

```text
{
    "sku":  "BEAN-ETH-1KG",
    "available":  35,
    "reserved":  5,
    "details":  {
                    "supplier":  {
                                     "name":  "Highland Roasters",
                                     "contact":  "@{email=orders@highland.example}"
                                 }
                }
}
{"sku":"BEAN-ETH-1KG","available":35,"reserved":5,"details":{"supplier":{"name":"Highland Roasters","contact":{"email":"orders@highland.example"}}}}
```

Look at `contact` in the first result: it is now the **string** `@{email=orders@highland.example}`, not an object. No error, no warning in 5.1. A script that saved this file and a later script that read `contact.email` would get `$null`. In PowerShell 7 the same command prints a warning that the depth was exceeded. The depth counts levels below the object you pass in: here `details` is level 1, `supplier` level 2, `contact` level 3.

`ConvertFrom-Json -AsHashtable` is not available in 5.1; a quick check proves it:

```powershell
(Get-Command ConvertFrom-Json).Parameters.Keys -contains 'AsHashtable'
```

```text
False
```

On PowerShell 7 the same line prints `True`.

### 7.3 XML: navigation and XPath

```powershell
[xml]$x = Get-Content .\supplier.xml -Raw
$x.suppliers.supplier.Count
$x.suppliers.supplier[0].name
$x.suppliers.supplier[0].item | ForEach-Object { "$($_.sku) $($_.incoming)" }
(Select-Xml -Path .\supplier.xml -XPath '//item[@incoming > 0]').Node | ForEach-Object sku
(Select-Xml -Xml $x -XPath '//supplier[@name="Paper Goods Co"]/item').Node.eta
$x.suppliers.supplier[2].item.incoming.GetType().Name
```

```text
3
Highland Roasters
BEAN-ETH-1KG 20
BEAN-KEN-500G 24
BEAN-ETH-1KG
BEAN-KEN-500G
CUP-12OZ-50
2026-11-25
String
```

Three suppliers; the XPath `[@incoming > 0]` keeps only items with deliveries on the way (the oat-milk item has `incoming="0"`); and `incoming` is a `String` that you must cast. The XPath in the fourth line combines an attribute filter on `supplier` with a child step.

### 7.4 Text: named captures, all matches and Select-String

The second line of `reservations.log` is a failure:

```powershell
$line = Get-Content .\reservations.log | Select-Object -Index 1
$line
if ($line -match 'order=(?<order>\S+) sku=(?<sku>\S+) requested=(?<req>\d+)') {
    $Matches.order; $Matches.sku; $Matches.req.GetType().Name
}
```

```text
2026-11-12T09:14:41Z WARN  reservation failed order=ORD-1004 sku=BEAN-COL-1KG requested=5 available=2 reason=insufficient_stock
ORD-1004
BEAN-COL-1KG
String
```

`requested` is a `String`: cast it with `[int]$Matches.req`. Next, every SKU in the whole file at once, and a regex split and replace:

```powershell
$all = [regex]::Matches((Get-Content .\reservations.log -Raw), 'sku=(?<sku>[A-Z0-9-]+)')
$all.Count
$all[0].Groups['sku'].Value
"a,b;c" -split '[,;]'
"2026-11-14" -replace '(\d+)-(\d+)-(\d+)', '$3/$2/$1'
```

```text
6
BEAN-COL-1KG
a
b
c
14/11/2026
```

The file has 4 failures and 2 `INFO ... reservation ok` lines that also contain `sku=`, so there are 6 `sku=` matches: a pattern that is too loose (it ignores `WARN`) would count the successes too. `Select-String` searches by line and keeps the position:

```powershell
Select-String -Path .\reservations.log -Pattern 'reason=(\w+)' |
    ForEach-Object { '{0}:{1}: {2}' -f $_.Filename, $_.LineNumber, $_.Matches[0].Groups[1].Value }
(Select-String -Path .\reservations.log -Pattern 'WARN').Count
```

```text
reservations.log:2: insufficient_stock
reservations.log:4: insufficient_stock
reservations.log:6: sku_unknown
reservations.log:7: insufficient_stock
4
```

Four `WARN` lines, matching the four `reason=` lines. Counting the matches against a number you can see is the best defence against a pattern that is quietly wrong.

### 7.5 A native command as CSV

```powershell
tasklist /fo csv | ConvertFrom-Csv | Select-Object -First 2 | Format-List
```

```text
Image Name   : System Idle Process
PID          : 0
Session Name : Services
Session#     : 0
Mem Usage    : 8 K

Image Name   : System
PID          : 4
Session Name : Services
Session#     : 0
Mem Usage    : 172 K
```

`tasklist /fo csv` is a native command with a CSV switch, so the output is parsed with `ConvertFrom-Csv`. Property names with spaces such as `Image Name` need quotes or braces: `$_.'Image Name'`. The memory column is text such as `172 K`, so a numeric comparison needs `[int](($_.'Mem Usage') -replace '\D', '')`. The exact numbers differ on every machine.

### 7.6 Compare, group and report

Build the two normalised sets used in the lab, then compare:

```powershell
$a = Import-Csv .\stock.csv | ForEach-Object { [pscustomobject]@{ Sku = $_.sku; Qty = [int]$_.qty_on_hand } }
$b = (Get-Content .\api.json -Raw | ConvertFrom-Json).items |
     ForEach-Object { [pscustomobject]@{ Sku = $_.sku; Qty = $_.available + $_.reserved } }
Compare-Object $a $b -Property Sku, Qty | Sort-Object Sku, SideIndicator | Format-Table -AutoSize
Compare-Object $a $b -Property Sku | Format-Table -AutoSize
```

```text
Sku           Qty SideIndicator
---           --- -------------
BEAN-COL-1KG   25 <=
BEAN-COL-1KG   23 =>
BEAN-KEN-500G  12 <=
BEAN-KEN-500G  16 =>
GRND-ESP-250   18 <=
TEA-EARL-100   15 =>

Sku          SideIndicator
---          -------------
TEA-EARL-100 =>
GRND-ESP-250 <=
```

The first comparison shows quantity differences as pairs; the second, comparing only `Sku`, shows presence differences only (`GRND-ESP-250` exists only in the CSV, `TEA-EARL-100` only in the API). Notice that `BEAN-KEN-500G` is 12 in the CSV and 16 in the API because the API total includes 4 reserved units. Whether that is a "mismatch" or a different definition of stock is a decision for the business; the script's job is to make it visible.

Grouping and HTML:

```powershell
(Get-Content .\api.json -Raw | ConvertFrom-Json).items |
    Group-Object { $_.details.supplier.name } | Select-Object Count, Name | Format-Table -AutoSize
$a | Select-Object -First 2 | ConvertTo-Html -Fragment
```

```text
Count Name
----- ----
    3 Highland Roasters
    2 Santos Direct
    2 Paper Goods Co
    1 Dairy Free Ltd
<table>
<colgroup><col/><col/></colgroup>
<tr><th>Sku</th><th>Qty</th></tr>
<tr><td>BEAN-ETH-1KG</td><td>40</td></tr>
<tr><td>BEAN-COL-1KG</td><td>25</td></tr>
</table>
```

### 7.7 A configuration difference report

A small recursive function flattens an object into path and value rows:

```powershell
function ConvertTo-FlatPath {
    param([Parameter(Mandatory)]$InputObject, [string]$Prefix = '')
    foreach ($p in $InputObject.PSObject.Properties) {
        $path = if ($Prefix) { "$Prefix.$($p.Name)" } else { $p.Name }
        if ($p.Value -is [System.Management.Automation.PSCustomObject]) {
            ConvertTo-FlatPath -InputObject $p.Value -Prefix $path
        } else {
            [pscustomobject]@{ Path = $path; Value = ($p.Value -join ',') }
        }
    }
}
$staging = '{"cache":{"ttl":60,"size":128},"db":{"host":"db1","port":5432},"debug":true}' | ConvertFrom-Json
$prod    = '{"cache":{"ttl":300,"size":128},"db":{"host":"db2","port":5432},"workers":4}'  | ConvertFrom-Json
$a = ConvertTo-FlatPath $staging
$b = ConvertTo-FlatPath $prod
$ia = @{}; $a | ForEach-Object { $ia[$_.Path] = $_.Value }
$ib = @{}; $b | ForEach-Object { $ib[$_.Path] = $_.Value }
$report = foreach ($k in (@($ia.Keys) + @($ib.Keys) | Sort-Object -Unique)) {
    if ($ia[$k] -ne $ib[$k]) { [pscustomobject]@{ Path = $k; Staging = $ia[$k]; Production = $ib[$k] } }
}
$report | Format-Table -AutoSize
```

The `foreach` statement cannot be piped directly, so its output is collected in `$report` first. The table prints:

```text
Path      Staging Production
----      ------- ----------
cache.ttl 60      300
db.host   db1     db2
debug     True
workers           4
```

`db.port` and `cache.size` are equal, so they are absent; `debug` exists only in staging and `workers` only in production. The `-join ','` turns array values into one comparable string. The report reads like a change list, and masking secrets is a one-line filter on `Path` before saving.

### 7.8 YAML (not run here)

With `powershell-yaml` installed the round trip is two lines. This was **not run on the authoring machine** (the module was not installed and the lesson avoids changing the machine), so check the output on your own:

```powershell
Install-Module powershell-yaml -Scope CurrentUser
$cfg = 'name: web
replicas: 3
ports:
  - 80
  - 443' | ConvertFrom-Yaml
$cfg.replicas
$cfg.ports -join ','
$cfg | ConvertTo-Yaml
```

Expected: `3`, `80,443`, then the document written back (key order may differ unless you used `-Ordered` when reading).

### 7.9 Common errors in this section

| Message or symptom | Cause | Fix |
|---|---|---|
| `Cannot index into a null array` on `$j.items[0]` | The JSON has a different top-level shape, or the file was empty | Print `$j \| Get-Member` and check the property names |
| `ConvertFrom-Json : Invalid JSON primitive` | The text is not JSON (an error page, or a BOM or comment) | Print the first 200 characters of the text |
| `Cannot convert value "x" to type "System.Int32"` | A CSV cell is empty or not numeric | Test with `[int]::TryParse` or filter blank rows |
| `Cannot convert value ... to type "System.Xml.XmlDocument"` | The text is not well-formed XML (an unescaped `&`) | Fix the source or read with `-Raw` and inspect |
| `ConvertTo-Json` output has `@{...}` text | Depth exceeded | Add `-Depth 10` or higher |
| `$Matches` is empty after `-match` on an array | `-match` on an array filters; it does not set `$Matches` | Loop over the elements |

## 8. Hands-on lab

**C07-LAB09: Reconcile Brewbase inventory exports** (local, free, about 90 minutes). The lab folder is `labs/LAB09_Reconcile_Brewbase_Inventory_Exports/`.

`setup.ps1` copies four input files into `%TEMP%\c07-lab09\data`: `stock.csv` (the warehouse export), `api.json` (the orders-api dump with nested supplier details), `supplier.xml` (incoming deliveries) and `reservations.log` (INFO, WARN and ERROR lines). You write `Reconcile-Inventory.ps1`, which must:

1. read the three structured files into typed objects (the API quantity is `available` plus `reserved`);
2. list every SKU whose counts disagree or that exists in only one source, as `mismatches.csv`;
3. parse the `WARN ... reservation failed` lines with named captures into `failures.csv` (order, SKU, requested, available, reason, time);
4. write `report.html` with a summary, a mismatch table, a failure table and a "Failures by SKU" table.

`check.ps1` runs your script and prints one `PASS` or `FAIL` line per requirement: the four mismatches by name and kind, the four parsed failures, no `#TYPE` line, no INFO or ERROR lines in the failures, and the content of the HTML. It fails before your script exists and passes after `solution.ps1`. No network is needed.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Comparing CSV text to JSON numbers | Every row looks different, or none does | Cast to `[int]` once, at the edge |
| Sorting or filtering numbers read from a CSV as text | `100` before `20`; `-gt` gives odd results | Sort by a cast: `Sort-Object { [int]$_.n }` |
| Forgetting `-NoTypeInformation` in scripts that also run on 5.1 | A `#TYPE ...` first line breaks the next reader | Always add it |
| `ConvertTo-Json` without `-Depth` | Nested objects become `@{...}` text, no error in 5.1 | `-Depth 10` or more, and test the round trip |
| Piping a one-item array to `ConvertTo-Json` | Consumer expecting a list gets an object | `ConvertTo-Json -InputObject @($x)` |
| Using `-AsHashtable` in a script that must run on 5.1 | Parameter not found error | Use `[pscustomobject]` access, or require PowerShell 7 |
| `-split '.'` or `-split '|'` | Empty strings, or a split between every character | Escape: `'\.'`, `'\|'`, or use `[regex]::Escape()` |
| `-replace` with `"$1"` in double quotes | The replacement is empty (PowerShell expanded `$1` as a variable) | Single quotes: `'$1'` |
| A pattern with no anchor word | Counts include lines you did not intend | Anchor on a distinctive token and compare the count to a known number |
| `-match` on an array then reading `$Matches` | `$Matches` is empty | Match each element in a loop |
| Parsing `ConvertFrom-String` output | Command not found on PowerShell 7 | Use `-split`, regex or a machine-readable switch |
| Parsing the output of a failed command | Plausible but wrong objects | Check `$LASTEXITCODE` first |
| Writing secrets into a difference report | Passwords in an HTML file | Mask by key name before saving (L11) |

**Debugging approach.** (1) Look at the raw text: `Get-Content file -TotalCount 5`. (2) Look at the parsed object: `$x | Get-Member` and `$x | Format-List *`. (3) Look at the type: `.GetType().Name` on one value. (4) Count: how many rows did you expect and how many did you get? (5) For a regex, test one line in the console, then in regex101 (.NET flavour), before looping.

## 10. Best practices

- Parse once at the edge into typed objects; do all logic on the objects, not on strings.
- Use the right parser for the format. Never split CSV, JSON or XML with `-split` or a regex.
- Always give `ConvertTo-Json` a `-Depth` that fits the data, and `-Compress` when writing log lines.
- Write `Export-Csv -NoTypeInformation -Encoding UTF8` in scripts that must behave the same on 5.1 and 7.
- Use named captures; they are self-documenting and they survive a pattern edit.
- Anchor patterns and **count** the results against a number you know. Treat "zero matches" as an error to investigate, not as success.
- Prefer a machine-readable output switch (`/fo csv`, `-o json`, `--format json`) over parsing text for people.
- Index by key in a hashtable instead of re-filtering an array for each row.
- Keep secrets out of reports and diffs: mask by key name before writing.
- Pin and review third-party modules such as powershell-yaml before using them in a pipeline.
- Test parsers with a small file of awkward rows: an empty value, a comma in a quoted field, a missing property.

## 11. Knowledge check

1. A CSV column `qty` holds `9`, `100` and `20`. After `Import-Csv` and `Sort-Object qty`, in what order do the rows come and why? How do you fix it?
2. You run `$obj | ConvertTo-Json` and save the result. Later a script reading it finds `contact` is the string `@{email=a@b.example}` instead of an object. What happened, in which versions is it silent, and what is the fix?
3. Which of these exist in Windows PowerShell 5.1: `ConvertFrom-Json -AsHashtable`, `ConvertFrom-Yaml`, `Export-Csv -NoTypeInformation`, `ConvertFrom-String`? Say what you would do on a machine where a script must run on both 5.1 and 7.
4. Write an expression that extracts the order number and quantity (as an integer) from `reservation failed order=ORD-1004 sku=BEAN-COL-1KG requested=5`, using named captures.
5. Scenario: your pattern for failures counts 6 lines but the log shows 4 `WARN` lines. List two likely causes and how you would confirm each.
6. Explain the difference between `Compare-Object $a $b -Property Sku` and `Compare-Object $a $b -Property Sku, Qty`. What does `<=` mean? Why does a SKU with a changed quantity appear twice in the second?
7. Why is YAML parsing not built into PowerShell, and what are two precautions when you use the community module?
8. Write the XPath for `item` elements whose `incoming` attribute is greater than 0, and the PowerShell that returns their `sku` values from `supplier.xml`.
9. What is wrong with `"2026-11-14" -replace '(\d+)-(\d+)-(\d+)', "$3/$2/$1"`, and what does it print?
10. Practical: given `a.json` and `b.json`, outline in four steps how you would produce a report of added, removed and changed settings, without printing any value whose path contains `password`.

Answers are in `exercises/L09_answers.md`.

## 12. Practical assignment

Write `Compare-Config.ps1`, a script that compares two JSON configuration files and reports the differences.

**Parameters:** `-ReferencePath`, `-DifferencePath` (both mandatory files) and `-OutDir` (created if missing).

**It must:**

- read both files, failing with a clear message that names the file if one is missing or is not valid JSON;
- flatten nested objects into dotted paths (`db.port`) and compare them;
- classify each difference as `Added` (only in the difference file), `Removed` (only in the reference file) or `Changed`;
- write `diff.csv` (columns `Path`, `Kind`, `Reference`, `Difference`) and `diff.html` (a summary sentence such as "3 changed, 1 removed, 1 added" and a table);
- mask the values of any path containing `password`, `token`, `secret` or `key` with `***` in both files, **while still detecting that such a value changed**;
- exit 0 and report "no differences" when the files are equal, and exit 1 when there are differences, so it can be used in a pipeline.

Use `Set-StrictMode -Version Latest` and `$ErrorActionPreference = 'Stop'` (L08).

**Acceptance criteria:** with a staging file and a production file that differ in two values, one setting only in staging and one only in production, plus a different `db.password`, the script exits 1, writes five rows with the right kinds, shows `***` for the password in both columns, and the strings `s3cret` and any other real password do not appear anywhere in `diff.csv` or `diff.html`; with two identical files it exits 0; with a file that is not JSON it fails with a message naming that file. Hints in `exercises/L09_hints.md`; solution in `exercises/L09_solution.md`.

## 13. Lesson summary

- Parse at the edge into typed objects, work on objects, then write out. CSV, JSON, XML and YAML each have a parser; text needs regular expressions.
- `Import-Csv` returns strings; cast numbers. Use `-NoTypeInformation` and an explicit `-Encoding` when scripts run on 5.1 and 7.
- `ConvertTo-Json` truncates below depth 2 by default; always set `-Depth` and test the round trip. `-AsHashtable` is PowerShell 7 only and dates are strings in 5.1.
- `[xml]` and `Select-Xml` with XPath navigate XML; everything inside is text.
- YAML needs a community module (powershell-yaml); treat it as a dependency to pin and review.
- `-match` with named groups fills `$Matches`; `[regex]::Matches` finds all; `Select-String` searches files; `-split` and `-replace` take regexes. Anchor patterns and count matches.
- `Compare-Object -Property` compares by chosen properties and reports `<=` and `=>`; `Group-Object` counts; `ConvertTo-Html` builds reports.

## 14. Further learning

All optional.

- **PowerShell documentation** (Microsoft): see about_Regular_Expressions, about_Comparison_Operators and the pages for `ConvertFrom-Json`, `ConvertTo-Json`, `Import-Csv` and `Select-Xml`. https://learn.microsoft.com/en-us/powershell/
- **regex101** (regex101): test and explain a pattern interactively; choose the .NET flavour. https://regex101.com/
- **PowerShell 101** (Microsoft, Mike F. Robbins): a free online book that covers the pipeline and working with data. https://learn.microsoft.com/en-us/powershell/scripting/learn/ps101/00-introduction
