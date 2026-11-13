---
id: C05-L04
course: C05
module: C05-M1
title: Lists, dictionaries and sets for inventories
level: beginner
type: hands-on
estimated_minutes: 150
prerequisites: [C05-L03]
environment: local
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS, or WSL2 Ubuntu 24.04", "CPython 3.12 or newer (examples recorded with 3.13)", "In-browser Python on the course website"]
diagrams: [C05-D02]
labs: [C05-LAB04]
browser: {runtime: python, mode: full}
deprecations: [DEP-20, DEP-40a]
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Lists, dictionaries and sets for inventories

## 1. Lesson introduction

Every operations question is really a question about a collection. Which hosts are in production? Which of them still run an operating system that no longer gets security patches? Which hosts exist in the inventory but are missing from monitoring? Which role has no staging host to test on? The answers live in data that you already have: a spreadsheet, a CMDB export, the output of a cloud API, a YAML file. What decides whether you get the answer in four lines of Python or forty is how you hold that data in memory.

So far you have worked with single values: one number, one string, one threshold. This lesson introduces Python's four built-in **collection types**: the **list** (an ordered, changeable sequence), the **tuple** (an ordered, fixed sequence), the **dictionary** (a lookup table from keys to values) and the **set** (an unordered group of unique items). It adds the three tools you will use with them every day: **comprehensions** (build a new collection from an old one in one line), **sorting with a key function**, and the `collections` module (`Counter`, `defaultdict`, `namedtuple`).

**The problem this lesson solves:** you will be handed an inventory of forty Brewbase hosts and asked operational questions about it. You will choose the right structure for each question, build and update nested data that models servers and their services, and answer questions such as "which hosts are missing from monitoring?" with a single set subtraction instead of nested loops. You will also meet the most notorious Python trap, **aliasing** (two names for one list), and a preview of the related mutable-default-argument bug, because both have caused real outages in automation scripts.

## 2. Prerequisites

- Values, types, strings and f-strings (C05-L02); `if`, `for`, `while`, truthiness (C05-L03).
- Python 3.12 or newer. The lab inventory is a Python file, so no extra libraries are needed.
- Helpful but not required: the idea of an inventory of servers from C01 and C02. If "environment" (prod, staging, dev) is new, it means the separate copies of a system used for live traffic, for testing releases, and for development.

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Choose between list, tuple, dict and set for a given inventory or reporting task.
2. Build, query and update nested data structures that model servers and services.
3. Write list and dict comprehensions that filter and transform inventory data.
4. Sort and group records with key functions and `collections.Counter` and `defaultdict`.

## 4. Conceptual explanation

### 4.1 Lists: ordered, changeable sequences

A **list** holds items in order. You write it with square brackets: `hosts = ["web-prod-01", "web-prod-02"]`. Items can be of any type, and one list can mix types, though in operations scripts a list usually holds one kind of thing (host names, or ports, or records).

You reach an item by its **index**, counting from zero: `hosts[0]` is the first, `hosts[-1]` the last (negative indexes count from the end). A **slice** takes a range: `hosts[1:3]` is items 1 and 2 (the stop index is excluded, as with `range`), `hosts[:2]` the first two, `hosts[::2]` every second item. A slice always returns a **new** list.

The methods you will use constantly:

| Method | What it does |
|---|---|
| `append(x)` | add one item at the end |
| `extend(iterable)` | add every item of another iterable at the end |
| `insert(i, x)` | put `x` before index `i` |
| `remove(x)` | delete the first item equal to `x`; `ValueError` if absent |
| `pop()` / `pop(i)` | delete and **return** the last item (or item `i`) |
| `index(x)` | position of the first item equal to `x`; `ValueError` if absent |
| `sort()` | sort **in place** and return `None` (section 4.8) |
| `len(x)`, `x in lst` | length; membership test |

Two details beginners trip over. First, `append` adds its argument as **one** item: `hosts.append(["a", "b"])` adds a list inside the list, while `hosts.extend(["a", "b"])` adds two items. Second, methods that change a list in place, like `append`, `sort` and `remove`, return `None`; writing `hosts = hosts.sort()` throws your list away.

The membership test `x in lst` looks at items one by one, so on a list of a million entries it can take a million comparisons. For a short list that is irrelevant; for large collections a set or dictionary (below) is the right tool.

### 4.2 Copying versus aliasing

A variable in Python is a **name attached to an object**, not a box that holds a value. `alias = hosts` does not copy the list; it gives the same list a second name. Change the list through either name and both names see the change.

```python
a = [1, 2, 3]
b = a            # b is another name for the same list
b.append(4)      # a is now [1, 2, 3, 4] too
```

To get an independent list, copy it: `a.copy()`, `list(a)` or `a[:]`. But these make a **shallow copy**: a new outer list whose items are the *same objects* as before. If the items are themselves lists or dictionaries, the copy and the original still share them. `copy.deepcopy(a)` copies the whole structure. Section 7.1 shows the difference with real output. Aliasing is the reason a function that "just adds a host to the list it was given" can quietly change its caller's data (section 4.10).

Python draws a line between **mutable** objects, which can change after creation (list, dict, set), and **immutable** ones, which cannot (int, float, str, tuple). Aliasing matters only for mutable objects. Two names for the string `"web"` are harmless because nobody can modify that string.

### 4.3 Tuples and unpacking

A **tuple** is an ordered sequence that cannot be changed after creation: `endpoint = ("db-prod-01", 5432)`. Use a tuple for a small fixed record whose positions have meaning (host, port), and a list for a collection of similar things that grows and shrinks. A one-item tuple needs a trailing comma, `(5432,)`, because `(5432)` is just a number in parentheses.

**Unpacking** splits a sequence into names in one statement: `host, port = endpoint`. A starred name collects the rest: `first, *rest = [1, 2, 3, 4]` gives `first = 1` and `rest = [2, 3, 4]`. Swapping two values, `a, b = b, a`, is tuple unpacking too. You met unpacking in `for host, port in zip(...)` in C05-L03; this is the general mechanism.

Because tuples are immutable (and so hashable, section 4.4) they can be used as dictionary keys and set members, while lists cannot. `{("web", "prod"): 5}` is valid; a list as a key raises `TypeError: unhashable type: 'list'`.

### 4.4 Dictionaries: lookup by key

A **dictionary** (`dict`) maps **keys** to **values**: `host = {"name": "web-prod-01", "role": "web"}`. You look a value up by its key, `host["role"]`, and the lookup takes about the same time whether the dictionary has ten entries or ten million. Dictionaries keep **insertion order** (since Python 3.7), which makes them predictable to print and iterate.

Keys must be **hashable**, which in practice means immutable: strings, numbers and tuples of those. Values can be anything, including lists and other dictionaries.

The operations to know:

- `d[key]` reads a value and raises `KeyError` if the key is missing. `d[key] = value` adds or replaces.
- `d.get(key)` returns `None` for a missing key; `d.get(key, default)` returns your default. Use `get` whenever a missing key is an expected case, such as an optional field.
- `key in d` tests for a key (not a value).
- `d.keys()`, `d.values()`, `d.items()` give the keys, the values and `(key, value)` pairs; `for k, v in d.items():` is the standard loop.
- `d.update(other)` or `d | other` merges, with `other` winning on duplicate keys.
- `d.pop(key)` removes a key and returns its value; `d.pop(key, None)` does not fail if the key is absent; `del d[key]` removes without returning.
- `d.setdefault(key, default)` returns `d[key]`, first inserting `default` if the key was missing.

**Nested data.** Real inventory data is a dictionary of dictionaries, or a list of dictionaries, or both. You read it by chaining: `fleet["web-prod-01"]["disks"]["/var"]`. When any level might be missing, chain `get` with an empty-dictionary default: `fleet.get(name, {}).get("cpu", "n/a")`. The shape "list of dictionaries" is what JSON arrays of objects become in Python (C05-L10), which is why it is the standard shape for API results and for the lab inventory.

### 4.5 Sets: unique items and set arithmetic

A **set** is an unordered collection of **unique, hashable** items: `{"web", "db"}`. Adding an item that is already there changes nothing. Two things make sets special for operations work.

First, **deduplication**: `set(list_of_names)` removes duplicates in one step, and `len(set(x))` counts distinct items.

Second, **set arithmetic**, which turns "compare two lists" tasks into one operator:

| Expression | Meaning | Operations question |
|---|---|---|
| `a \| b` | union: in either | every host we know about |
| `a & b` | intersection: in both | hosts that are inventoried and monitored |
| `a - b` | difference: in `a` but not `b` | **hosts missing from monitoring** |
| `a ^ b` | symmetric difference: in exactly one | hosts where the two lists disagree |
| `a <= b` | `a` is a subset of `b` | every required package is installed |

Membership (`x in some_set`) is also much faster than for a list because sets use the same hashing as dictionaries. An empty set is written `set()`, not `{}`, because `{}` is an empty **dictionary**. Sets have no reliable order, so use `sorted(s)` when you need stable output (reports, tests).

### 4.6 Comprehensions

A **comprehension** builds a collection from an iterable in a single expression. The list form is `[expression for item in iterable if condition]`:

```python
prod_names = [h["name"] for h in HOSTS if h["env"] == "prod"]
```

Read it as "the name of each host h in HOSTS, if h is in prod". The `if` part is optional and filters; the expression part transforms. Dictionary and set comprehensions use braces: `{h["name"]: h for h in HOSTS}` builds a lookup by name; `{h["os"] for h in HOSTS}` builds the set of distinct operating systems. A comprehension in parentheses, passed straight to a function, is a **generator expression**: `sum(1 for h in HOSTS if "pci" in h["tags"])` counts matching hosts without building a list. `any(...)` and `all(...)` take such expressions to answer "is there at least one?" and "are all of them?".

A comprehension can hold two `for` clauses (`[(e, r) for e in envs for r in roles]` produces every combination), but past one `for` and one `if` a plain loop is more readable. The rule of thumb: if you cannot read it aloud as one sentence, write a loop.

### 4.7 Choosing a structure

Figure C05-D02 (section 5.1) turns this decision into a flow. In words:

- Need an ordered collection you will loop, sort or change: **list**.
- A small fixed record, or a compound key such as `(host, port)`: **tuple** (or `namedtuple`, section 4.9).
- Need to find a thing by its name: **dict**, keyed by that name. A list of 40 host records searched by name needs a loop every time; `by_name = {h["name"]: h for h in HOSTS}` makes each lookup instant.
- Need only "is it there?" or "what is different between these two groups?": **set**.

### 4.8 Sorting with key functions

`sorted(iterable)` returns a **new sorted list** and leaves the original alone; `lst.sort()` sorts the list **in place** and returns `None`. Both accept two optional keyword arguments: `reverse=True` for descending order, and `key=function`, a function called on each item to produce the value to compare. `sorted(HOSTS, key=lambda h: h["patched"])` sorts host records by patch date. A `lambda` is a one-expression anonymous function (functions are the subject of C05-L05); `operator.itemgetter("patched")` is an equivalent alternative for dictionary keys.

To sort by several criteria, return a tuple: `key=lambda h: (h["env"], h["role"], h["name"])` sorts by environment, then role, then name. To sort descending on a number but ascending on a name, negate the number: `key=lambda kv: (-kv[1], kv[0])`, the pattern used in the lab to break ties deterministically.

`min(iterable, key=...)` and `max(iterable, key=...)` return the item with the smallest or largest key, so "the least recently patched host" is `min(hosts, key=lambda h: h["patched"])`. Dates written as ISO text (`2026-05-09`, year-month-day) sort correctly as plain strings, which is one reason to prefer that format in data.

Beware two sorting surprises. Text sorts character by character, so `["web-1", "web-10", "web-9"]` sorts as `web-1, web-10, web-9`; sort by a key that extracts the number to fix it. And uppercase letters sort before lowercase; use `key=str.lower` for case-insensitive order.

### 4.9 The collections module

Three tools from `collections` remove most of the manual bookkeeping in report scripts.

- **`Counter`** counts items. `Counter(h["os"] for h in HOSTS)` returns a dictionary-like object from item to count. A missing item counts as `0` instead of raising `KeyError`. `.most_common(n)` returns the `n` biggest `(item, count)` pairs. When counts tie, `most_common` keeps first-seen order, which depends on the input order; when a report must be reproducible, sort explicitly with a tie-breaker.
- **`defaultdict(factory)`** is a dictionary that creates a missing value on first access by calling `factory`. `by_env = defaultdict(list)` lets you write `by_env[h["env"]].append(h["name"])` without first checking whether the key exists. One trap: reading a missing key (`by_env["nothing"]`) also **creates** it; use `in` to test membership without that side effect.
- **`namedtuple`** makes a tuple whose positions have names: `Host = namedtuple("Host", ["name", "role", "env"])`. Values are read as `h.role` instead of `h[1]`, and the object stays immutable and lightweight. (Later lessons introduce `dataclass`, the more flexible modern alternative.)

### 4.10 A preview: mutable default arguments

Section 4.2's aliasing has a famous cousin. A function parameter's default value is created **once**, when the function is defined, not each time it is called. If that default is a list, every call that does not pass its own list shares and mutates the same one. Section 7.8 demonstrates it; the fix is `fleet=None` followed by `if fleet is None: fleet = []`. C05-L05 returns to this in the context of functions and scope.

### Key terms

- **List / tuple:** ordered sequence, changeable / fixed.
- **Dictionary (dict):** key-to-value lookup table; keys must be hashable.
- **Set:** unordered collection of unique hashable items; supports union, intersection and difference.
- **Index / slice:** one position / a range of positions (stop excluded).
- **Mutable / immutable:** can / cannot be changed after creation.
- **Alias:** a second name for the same object. **Shallow copy:** new outer container, shared inner objects.
- **Unpacking:** assigning the items of a sequence to several names at once.
- **Comprehension:** one-expression way to build a list, dict or set.
- **Key function:** the `key=` argument that tells `sorted`, `min` and `max` what to compare.
- **Hashable:** has a fixed fingerprint so it can be a dict key or set member.

## 5. Architecture and working principles

### 5.1 Choosing the structure

```mermaid
%% C05-D02 Choosing a data structure for operations data
%% Used in: C05-L04. Alt text: A decision flow starting from "what do I need to store": an ordered collection you will change is a list; a fixed record of a few positions is a tuple or namedtuple; lookups by a name or key lead to a dict; only membership and set arithmetic such as "which hosts are missing" lead to a set; counting leads to Counter and grouping leads to defaultdict(list).
flowchart TD
    Q["What do I need to store?"] --> ORD{"Do I look items up by a name or key<br/>(host name, port, status code)?"}
    ORD -->|"yes"| VAL{"Do I store a value for each key?"}
    VAL -->|"yes: host -> details"| DICT["dict<br/>by_name = {h['name']: h for h in hosts}"]
    VAL -->|"no: only 'is it in there?'"| SET["set<br/>fast membership, no duplicates,<br/>union / difference / intersection"]
    ORD -->|"no"| SEQ{"Does order or duplication matter,<br/>or will I sort and loop it?"}
    SEQ -->|"yes, and it changes"| LIST["list<br/>append, sort, slice"]
    SEQ -->|"yes, but it is a fixed record<br/>(host, port) that never changes"| TUP["tuple or namedtuple<br/>can be a dict key or set member"]
    SEQ -->|"no: I only need unique items"| SET
    DICT --> EXT{"Counting or grouping?"}
    EXT -->|"count occurrences"| CNT["collections.Counter"]
    EXT -->|"collect items per key"| DD["collections.defaultdict(list)"]
    EXT -->|"no"| PLAIN["plain dict, .get(key, default)"]
```

*Figure C05-D02: choosing a data structure for operations data.*

1. Start from the question you must answer, not from the data you have. "Which host is this?" is a lookup, so you want a dict keyed by name.
2. If you look things up by a key, you want a **dict** when each key has a value (host to details) and a **set** when you only ask whether something is present.
3. If you do not look things up, ask whether order or duplicates matter. A sequence you loop over, sort or grow is a **list**.
4. A fixed little record, such as `(host, port)`, is a **tuple**; being immutable it can also serve as a dict key or a set member.
5. Only unique items needed: a **set**.
6. Once you have a dict, the last question is whether you are counting (`Counter`) or grouping items per key (`defaultdict(list)`).

*Alt text: A decision flow starting from "what do I need to store": an ordered collection you will change is a list; a fixed record of a few positions is a tuple or namedtuple; lookups by a name or key lead to a dict; only membership and set arithmetic such as "which hosts are missing" lead to a set; counting leads to Counter and grouping leads to defaultdict(list).*

### 5.2 The shape of operations data

Almost all the data you will handle in this course has one of three shapes, and each has a standard answer.

- **A list of records** (a list of dictionaries): the output of an API, a parsed CSV, a JSON array. Loop over it, filter it with a comprehension, sort it with a key function.
- **A lookup table** (a dictionary from key to record or to a number): built *from* a list of records when you need fast access by name, or when counting.
- **Two groups to compare** (two sets): built from the other two shapes with a set comprehension, then compared with `-`, `&` and `^`.

A typical script converts between them: list of records in, a dict or a set built for the question, a small summary out. Keep each conversion as a visible, named step (`names = {h["name"] for h in HOSTS}`), because that is what makes the code readable a month later.

### 5.3 Working principles

- Choose the structure for the **question**, not for the input format.
- Prefer `get(key, default)` where a missing key is normal and `d[key]` where it would be a bug, so that the bug raises `KeyError` instead of passing silently.
- Never modify a collection while looping over it (section 7.8); build a new one instead.
- Use sets for "which are missing" questions; never nested loops.
- Make report output deterministic: `sorted()` anything that came from a set and tie-break every sort.
- Copy deliberately. Know whether a function mutates its argument and say so in its name or docstring.

## 6. Real-world engineering examples

These are illustrative scenarios of the kind operations teams meet regularly.

- **The decommissioned server that kept alerting.** A team kept the list of monitored hosts and the CMDB inventory in different files. Every quarter someone compared them by eye. A five-line script computed `monitored - inventoried` (hosts monitored but no longer existing: noise) and `inventoried - monitored` (hosts nobody would notice failing: risk). The first run found eleven stale alert rules and six unmonitored production servers.
- **The shared default list.** A deployment helper declared `def deploy(service, targets=[])` and appended each target it handled. In a long-running process the second deployment re-deployed to the first one's targets too. Nothing failed; the wrong hosts simply got extra releases. Switching to `targets=None` ended it.
- **The aliased baseline.** A drift-detection script stored `baseline = current` and then modified `current` while processing. Because both names pointed at the same dictionary, the baseline changed as well and drift was never reported. `copy.deepcopy(current)` fixed it, and a test that mutates the original and asserts the baseline is unchanged now guards it.
- **Sorted as text.** A cleanup job sorted snapshot names like `snap-9` and `snap-10` as strings, so "oldest 5 to delete" included the newest snapshots. Sorting by a key that extracts the number (or, better, by the creation timestamp) made it correct.

## 7. Technical demonstration

All outputs were recorded with CPython 3.13. Run the examples in the REPL, as files, or in the in-browser Python. Sections 7.4 to 7.7 use the lab inventory `inventory.py` (40 hosts, each a dictionary such as `{'name': 'web-prod-01', 'role': 'web', 'env': 'prod', 'os': 'ubuntu-24.04', 'tags': [], 'patched': '2026-06-28'}`, plus a set `MONITORED` of monitored host names). Run `bash setup.sh` in `C05-LAB04` to get the file, or write a few records of your own.

### 7.1 Lists, slices, aliasing and copies

```python
hosts = ["web-prod-01", "web-prod-02"]
hosts.append("db-prod-01")
hosts.extend(["db-prod-02", "cache-prod-01"])
print(hosts, len(hosts))
print(hosts[0], hosts[-1], hosts[1:3], hosts[:2], hosts[::2])
print("db-prod-01" in hosts, "db-prod-09" in hosts)
hosts.remove("cache-prod-01")
last = hosts.pop()
print(last, hosts)

nested = [1, 2, 3]
alias = nested
copy = nested.copy()
nested.append(4)
print(alias, copy, alias is nested, copy is nested)

a = ["x", ["y"]]
b = a.copy()          # shallow: the inner list is shared
b[1].append("z")
print(a, b)
import copy as cp
c = cp.deepcopy(a)    # deep: nothing shared
c[1].append("w")
print(a, c)
```

```text
['web-prod-01', 'web-prod-02', 'db-prod-01', 'db-prod-02', 'cache-prod-01'] 5
web-prod-01 cache-prod-01 ['web-prod-02', 'db-prod-01'] ['web-prod-01', 'web-prod-02'] ['web-prod-01', 'db-prod-01', 'cache-prod-01']
True False
db-prod-02 ['web-prod-01', 'web-prod-02', 'db-prod-01']
[1, 2, 3, 4] [1, 2, 3] True False
['x', ['y', 'z']] ['x', ['y', 'z']]
['x', ['y', 'z']] ['x', ['y', 'z', 'w']]
```

Line 5 shows the alias (`alias`) following the change while the copy does not. Line 6 is the shallow-copy trap: changing `b`'s inner list changed `a` as well. Line 7 shows the deep copy staying independent.

### 7.2 Tuples and unpacking

```python
point = ("db-prod-01", 5432)
host, port = point
first, *rest = ["a", "b", "c", "d"]
*init, last = [1, 2, 3]
a, b = 1, 2
a, b = b, a
print(host, port, first, rest, init, last, a, b)
try:
    point[1] = 1
except TypeError as e:
    print("TypeError:", e)
print((1,), type((1,)), type(()))
```

```text
db-prod-01 5432 a ['b', 'c', 'd'] [1, 2] 3 2 1
TypeError: 'tuple' object does not support item assignment
(1,) <class 'tuple'> <class 'tuple'>
```

### 7.3 Dictionaries and nested data

```python
host = {"name": "web-prod-01", "role": "web", "tags": ["backup"]}
print(host["name"], host.get("os"), host.get("os", "unknown"))
try:
    host["os"]
except KeyError as e:
    print("KeyError:", e)
host["os"] = "ubuntu-24.04"
host.update({"env": "prod", "role": "frontend"})
print(host)
for k, v in host.items():
    print(f"{k:>5} = {v}")
print("env" in host, "zone" in host)
print(host.pop("tags"), host.pop("zone", None))

fleet = {"web-prod-01": {"cpu": 4, "disks": {"/": 41, "/var": 77}}}
fleet["web-prod-01"]["disks"]["/var"] += 5
print(fleet)
print(fleet.get("db-prod-01", {}).get("cpu", "n/a"))
print({"a": 1, "b": 2} | {"b": 3})
```

```text
web-prod-01 None unknown
KeyError: 'os'
{'name': 'web-prod-01', 'role': 'frontend', 'tags': ['backup'], 'os': 'ubuntu-24.04', 'env': 'prod'}
 name = web-prod-01
 role = frontend
 tags = ['backup']
   os = ubuntu-24.04
  env = prod
True False
['backup'] None
{'web-prod-01': {'cpu': 4, 'disks': {'/': 41, '/var': 82}}}
n/a
{'a': 1, 'b': 3}
```

Note that `update` kept `role` in its original position but changed its value, and that `KeyError` messages show only the missing key.

### 7.4 Sets: which hosts are missing?

```python
from inventory import HOSTS, MONITORED
names = {h["name"] for h in HOSTS}
print(len(names), len(MONITORED))
print("not monitored:", sorted(names - MONITORED))
print("monitored but unknown:", sorted(MONITORED - names))
print("both:", len(names & MONITORED), "either:", len(names | MONITORED))
print(len(["a", "b", "a"]), len({"a", "b", "a"}), type({}), type(set()))
```

```text
40 39
not monitored: ['menu-prod-01', 'orders-prod-02', 'orders-prod-06']
monitored but unknown: ['db-stag-02', 'web-prod-09']
both: 37 either: 42
3 2 <class 'dict'> <class 'set'>
```

Check the arithmetic: 40 inventoried hosts, 3 of them unmonitored, so 37 are in both; 39 monitored names, 2 of them unknown, so 37 + 2 = 39. The union holds 37 + 3 + 2 = 42.

### 7.5 Comprehensions

```python
from inventory import HOSTS
prod_names = [h["name"] for h in HOSTS if h["env"] == "prod"]
print(len(prod_names), prod_names[:3])
by_name = {h["name"]: h for h in HOSTS}
print(by_name["db-prod-01"]["os"])
print(sorted({h["os"] for h in HOSTS}))
print([(h["name"], h["os"]) for h in HOSTS if h["os"].startswith("centos")])
print(sum(1 for h in HOSTS if "pci" in h["tags"]))
print(any(h["os"] == "centos-7" for h in HOSTS), all(h["patched"] >= "2026-01-01" for h in HOSTS))
```

```text
21 ['web-prod-01', 'web-prod-02', 'orders-prod-01']
ubuntu-22.04
['centos-7', 'rocky-9', 'ubuntu-20.04', 'ubuntu-22.04', 'ubuntu-24.04']
[('web-dev-01', 'centos-7'), ('menu-prod-02', 'centos-7'), ('cache-prod-01', 'centos-7'), ('cache-dev-01', 'centos-7'), ('orders-prod-05', 'centos-7')]
6
True True
```

### 7.6 Sorting, min and max with keys

```python
from inventory import HOSTS
oldest = sorted(HOSTS, key=lambda h: h["patched"])[:3]
print([(h["name"], h["patched"]) for h in oldest])
print(min(HOSTS, key=lambda h: h["patched"])["name"])
print(sorted(["web-10", "web-9", "web-1"]))
print(sorted(["web-10", "web-9", "web-1"], key=lambda n: int(n.split("-")[1])))
print(sorted(["b", "a", "C"]), sorted(["b", "a", "C"], key=str.lower))
nums = [3, 1, 2]
result = nums.sort()
print(result, nums)
```

```text
[('worker-stag-01', '2026-05-08'), ('menu-prod-01', '2026-05-09'), ('web-dev-01', '2026-05-12')]
worker-stag-01
['web-1', 'web-10', 'web-9']
['web-1', 'web-9', 'web-10']
['C', 'a', 'b'] ['a', 'b', 'C']
None [1, 2, 3]
```

The `['C', 'a', 'b']` line shows uppercase sorting first. The last line is the classic mistake: `nums.sort()` returns `None`.

### 7.7 Counter, defaultdict, namedtuple

```python
from collections import Counter, defaultdict, namedtuple
from inventory import HOSTS

c = Counter(h["os"] for h in HOSTS)
print(c.most_common(3))
print(c["windows"], c["rocky-9"])

by_env = defaultdict(list)
for h in HOSTS:
    by_env[h["env"]].append(h["name"])
print({k: len(v) for k, v in by_env.items()})
print(by_env["nothing"], "nothing" in by_env)

plain = {}
try:
    plain["x"].append(1)
except KeyError as e:
    print("KeyError", e)

Host = namedtuple("Host", ["name", "role", "env"])
first = Host(HOSTS[0]["name"], HOSTS[0]["role"], HOSTS[0]["env"])
print(first, first.role, first._asdict())

n = Counter()
for h in HOSTS:
    n[h["env"], h["role"]] += 1
print(n[("prod", "web")])
```

```text
[('ubuntu-22.04', 11), ('rocky-9', 11), ('ubuntu-24.04', 9)]
0 11
{'prod': 21, 'staging': 5, 'dev': 14}
[] True
KeyError 'x'
Host(name='web-prod-01', role='web', env='prod') web {'name': 'web-prod-01', 'role': 'web', 'env': 'prod'}
5
```

Notice that `ubuntu-22.04` and `rocky-9` both have 11 hosts and `most_common` listed them in first-seen order, not alphabetical order; the lab asks you to break such ties yourself. Also `"nothing" in by_env` is `True` after merely reading `by_env["nothing"]`.

### 7.8 Pitfalls: mutable defaults, shared rows, changing a list while looping

```python
def add_host(name, fleet=[]):
    fleet.append(name)
    return fleet

print(add_host("a"))
print(add_host("b"))
print(add_host("c", []))

def add_host_ok(name, fleet=None):
    if fleet is None:
        fleet = []
    fleet.append(name)
    return fleet

print(add_host_ok("a"), add_host_ok("b"))

grid = [[0] * 2] * 2          # two references to ONE inner list
grid[0][0] = 9
print(grid)
grid = [[0] * 2 for _ in range(2)]
grid[0][0] = 9
print(grid)

x = [1, 2, 3]
for i in x:
    if i == 2:
        x.remove(i)
print(x)
```

```text
['a']
['a', 'b']
['c']
['a'] ['b']
[[9, 0], [9, 0]]
[[9, 0], [0, 0]]
[1, 3]
```

The second call returned `['a', 'b']` although you never passed `"a"` again: the default list survived between calls. `[[0] * 2] * 2` repeats the same inner list. The last loop happened to produce a plausible-looking result, but modifying a list during iteration is unreliable (here, `3` was never visited as `2` was removed, because the later items shifted down); build a new list instead: `x = [i for i in x if i != 2]`.

## 8. Hands-on lab

The full lab is in [`../labs/LAB04_Query_A_Server_Inventory/README.md`](../labs/LAB04_Query_A_Server_Inventory/README.md). Summary:

- **Objective:** write `answers.py` that loads the provided Brewbase inventory (`inventory.py`, 40 hosts with role, environment, OS, tags and last patch date, plus the set of monitored host names) and prints answers to eight operational questions, one `Q1`..`Q8` line each.
- **Environment and cost:** ubu1 or WSL2 (tier `local`); free; about 60 minutes.
- **You will:** count hosts per environment, find production hosts on an end-of-life OS (`ubuntu-20.04`, `centos-7`), find roles with no staging host (set difference), rank operating systems with deterministic ties, list `pci`-tagged hosts outside production, count production hosts per role, compare inventory and monitoring (set arithmetic both ways), and find the least recently patched production host of each role.
- **Validation:** `check.sh` compares each line with `expected.txt`, and then runs your script against a hidden inventory with two extra hosts, so hard-coded answers fail.

**Browser practice:** the in-browser Python on this page loads the same inventory; use it to try the comprehensions of section 7 interactively.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `KeyError: 'os'` | `d["os"]` on a record that lacks the key | `d.get("os")` or `d.get("os", "unknown")` when the key is optional |
| `TypeError: unhashable type: 'list'` | A list used as dict key or set member | Convert to a tuple: `tuple(tags)`; or use the string |
| `hosts = hosts.sort()` leaves `hosts` as `None` | `sort()` works in place and returns `None` | `hosts.sort()` on its own line, or `hosts = sorted(hosts)` |
| Changing a copy changes the original | Alias, or shallow copy of nested data | `copy.deepcopy(x)`; or build new records instead of mutating |
| `{}` is a dict when you wanted an empty set | Braces with nothing inside are a dictionary | `set()` |
| Report output order changes between runs | Iterating a set, or sorting without a tie-breaker | `sorted(...)`; sort key `(-count, name)` |
| A function remembers items from earlier calls | Mutable default argument | Default `None`, create the list inside |
| `ValueError: list.remove(x): x not in list` | `remove` of an absent item | Test with `in` first, or use a set (`discard` never raises) |
| Every row of a grid changes together | `[[0] * n] * m` repeats one inner list | `[[0] * n for _ in range(m)]` |
| A `defaultdict` suddenly has extra empty keys | Reading a missing key creates it | Test with `key in d`, or use `d.get(key)` on a plain dict |
| `ValueError: too many values to unpack` | Unpacking into the wrong number of names | Check the length; use `first, *rest = ...` |
| Counts of top items differ from a colleague's | Ties in `most_common` keep input order | Sort with `key=lambda kv: (-kv[1], kv[0])` |

## 10. Best practices

- Pick the structure for the question: dict for lookups, set for membership and differences, list for sequences you loop or sort, tuple for fixed records.
- Use set difference, not nested loops, for "what is missing" questions, and print both directions (`a - b` and `b - a`): either one can be the bug.
- Use `get(key, default)` for optional fields and plain indexing for required ones, so that missing required data fails loudly.
- Never modify a collection while looping over it; build a new one with a comprehension.
- Never use a mutable default argument; use `None` and create the object inside the function.
- Know whether you hold a reference or a copy; use `copy.deepcopy` for nested baselines.
- Keep comprehensions to one `for` and one `if`; switch to a loop when it needs a second sentence to explain.
- Make output deterministic: sort anything that came from a set and break every tie in a sort key.
- Use ISO dates (`YYYY-MM-DD`) in data so that text sorting and date sorting agree.

## 11. Knowledge check

1. You must check 10,000 incoming host names against a list of 5,000 approved names, repeatedly. Which structure should hold the approved names, and why is a list a poor choice?
2. What do `{}` and `set()` create? Write the expression for the set of host names that appear in `inventory` but not in `monitoring`, both lists of strings.
3. After `a = [1, 2]`, `b = a`, `c = a.copy()`, `b.append(3)`, what are `a`, `b` and `c`? Then explain why `x = [["a"]]`, `y = x.copy()`, `y[0].append("b")` changes `x`, and how to prevent that.
4. Given `hosts = [{"name": "a", "env": "prod"}, {"name": "b", "env": "dev"}, {"name": "c", "env": "prod"}]`, write (a) a list of the production names, (b) a dictionary from name to env, and (c) the number of production hosts, each in one line.
5. Write one line that sorts a list of dictionaries `jobs` by `"priority"` descending and then by `"name"` ascending.
6. `counts = Counter(["a", "b", "b", "c", "c"])`. What does `counts.most_common(2)` return, and is the result safe to use in a test that compares against a fixed expected string? Why or why not?
7. A function `def add(name, hosts=[]): hosts.append(name); return hosts` is called as `add("x")` then `add("y")`. What does the second call return? Rewrite the function so each call without a list starts empty.
8. Scenario: your report script prints `top OS: ubuntu-22.04` on your laptop and `top OS: rocky-9` on a colleague's, for the same inventory, where both have 11 hosts. What is happening and how do you make the script deterministic?
9. Why does `by_env = defaultdict(list)` followed by `if "qa" in by_env:` behave differently from `if by_env["qa"]:`? Which one would you use to test whether the environment was seen, and what happens to `by_env` afterwards in each case?

## 12. Practical assignment

**Task: audit where Brewbase services run.** The platform team keeps a deployment table as a list of `(host, service, port)` tuples. Write `placement_audit.py` that finds problems in it. Put this data at the top of the file:

```python
DEPLOYMENTS = [
    ("web-prod-01", "nginx", 443), ("web-prod-01", "node-exporter", 9100),
    ("web-prod-02", "nginx", 443), ("web-prod-02", "node-exporter", 9100),
    ("orders-prod-01", "orders-api", 8080), ("orders-prod-01", "node-exporter", 9100),
    ("orders-prod-02", "orders-api", 8080), ("orders-prod-02", "debug-agent", 8080),
    ("db-prod-01", "postgres", 5432), ("db-prod-01", "node-exporter", 9100),
    ("db-prod-02", "postgres", 5432), ("cache-prod-01", "redis", 6379),
]
BACKED_UP = {"db-prod-01", "db-prod-02", "web-prod-01"}
STATEFUL = {"postgres", "redis"}
```

1. Print the services on each host, hosts in alphabetical order and each host's services in alphabetical order.
2. Report **port conflicts**: any `(host, port)` used by more than one service, with the services named.
3. Report hosts that run no `node-exporter` (the monitoring agent).
4. Report hosts that run a stateful service (`STATEFUL`) but are not in `BACKED_UP`.
5. Print the three most deployed services, most first, ties broken alphabetically.
6. Use only lists, tuples, dicts, sets, comprehensions, `sorted` and `collections`; no `import` other than `collections`.

**Acceptance criteria:** the output matches the reference output in the solution file exactly; adding `("web-prod-01", "debug-agent", 443)` to the table makes a conflict appear for `web-prod-01:443`; adding `("cache-prod-01", "node-exporter", 9100)` removes `cache-prod-01` from the monitoring-agent report; no result is computed with a nested loop over `DEPLOYMENTS`; every printed list is sorted, so two runs are identical.

Hints: [`../exercises/L04_hints.md`](../exercises/L04_hints.md) · Reference solution: [`../exercises/L04_solution.md`](../exercises/L04_solution.md) · Knowledge-check answers: [`../exercises/L04_answers.md`](../exercises/L04_answers.md)

## 13. Lesson summary

- A list is an ordered, changeable sequence; a tuple is fixed; a dict maps hashable keys to values; a set holds unique items. Choose by the question: lookup by name is a dict, "is it there / what is missing" is a set, a sequence to loop or sort is a list.
- Names are references: `b = a` shares one list. `copy()` is shallow; `copy.deepcopy` copies nested data. Methods that mutate in place (`append`, `sort`) return `None`.
- `d.get(key, default)` for optional keys, `d[key]` for required ones. Nested data is read by chaining; `items()` is the loop for key and value.
- Set arithmetic (`-`, `&`, `|`, `^`) answers comparison questions in one expression; sort sets before printing.
- Comprehensions filter and transform in one line (`[... for ... if ...]`, `{k: v ...}`, `{... ...}`); use generators with `sum`, `any` and `all`.
- `sorted`, `min` and `max` take `key=`; use tuples for multi-level order and `(-count, name)` for deterministic top-N.
- `Counter` counts, `defaultdict(list)` groups, `namedtuple` names tuple fields.
- Default arguments are evaluated once: never use a mutable one.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Python Tutorial (official)](https://docs.python.org/3/tutorial/) (Python Software Foundation): section 5, "Data Structures", covers lists, tuples, sets, dictionaries and comprehensions with more examples.
- [Automate the Boring Stuff with Python](https://automatetheboringstuff.com/) (Al Sweigart): the chapters on lists and on dictionaries and structuring data teach the same ideas from a beginner's side.
- [Python for Everybody (PY4E)](https://www.py4e.com/) (Charles Severance, University of Michigan): the lists, dictionaries and tuples chapters come with auto-graded exercises.
