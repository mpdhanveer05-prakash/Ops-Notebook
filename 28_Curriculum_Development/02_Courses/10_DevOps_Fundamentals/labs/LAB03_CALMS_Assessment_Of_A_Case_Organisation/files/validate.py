"""Validator for C10-LAB03. Usage: python validate.py <lab_dir> <case_file.md>
Prints PASS/FAIL lines and exits 1 if any FAIL. Python 3 standard library only.

It checks structure and evidence, not opinion: every score must be backed by a quotation that really appears in
the case file, and every improvement must be concrete. Whether your reading of the case is wise is for a reviewer
(see the rubric in the README)."""
import csv
import os
import re
import sys

lab, case_path = sys.argv[1], sys.argv[2]
case = re.sub(r"\s+", " ", open(case_path, encoding="utf-8").read()).lower()
fails = 0


def ok(msg):
    print("PASS " + msg)


def bad(msg):
    global fails
    fails += 1
    print("FAIL " + msg)


def in_case(quote):
    q = re.sub(r"\s+", " ", quote.strip().strip('"').strip()).lower()
    return len(q) >= 25 and q in case


def read_csv(name):
    p = os.path.join(lab, name)
    if not os.path.exists(p):
        bad(f"{name} not found (run setup.sh)")
        return []
    return list(csv.DictReader(open(p, newline="", encoding="utf-8")))


# 1. CALMS scores
rows = read_csv("scores.csv")
want = ["culture", "automation", "lean", "measurement", "sharing"]
got = [r.get("dimension", "").strip().lower() for r in rows if r.get("dimension", "").strip()]
if sorted(got) == sorted(want):
    ok("scores.csv has one row for each of the five CALMS dimensions")
else:
    bad(f"scores.csv needs exactly the rows {want} (found {got})")
scores = []
quotes = []
for r in rows:
    d = r.get("dimension", "").strip()
    if not d:
        continue
    try:
        s = int(r.get("score", "").strip())
        assert 1 <= s <= 5
        scores.append(s)
        ok(f"{d}: score {s}")
    except (ValueError, AssertionError):
        bad(f"{d}: score must be a whole number from 1 to 5")
    q = r.get("evidence", "")
    if in_case(q):
        ok(f"{d}: evidence quotation found in the case file")
        quotes.append(q.strip().lower())
    else:
        bad(f"{d}: evidence must be a quotation of at least 25 characters copied exactly from the case file")
if len(quotes) == len(set(quotes)) and quotes:
    ok("each dimension cites different evidence")
else:
    bad("two dimensions cite the same quotation; use different evidence for each")
if scores and len(set(scores)) > 1:
    ok("scores differ between dimensions")
elif scores:
    bad("every dimension has the same score; a real assessment rarely does")

# 2. Westrum
wp = os.path.join(lab, "westrum.md")
if os.path.exists(wp):
    t = open(wp, encoding="utf-8").read()
    m = re.search(r"classification:\s*(pathological|bureaucratic|generative)", t, re.I)
    if m:
        ok(f"Westrum classification given: {m.group(1).lower()}")
        if m.group(1).lower() == "bureaucratic":
            ok("classification matches the behaviours in the case file")
        else:
            bad("classification does not match the case behaviours: failure leads to 'justice' (procedure breached), messengers are neglected not punished, responsibilities are compartmented")
    else:
        bad("westrum.md needs a line 'classification: pathological|bureaucratic|generative'")
    qs = [ln for ln in re.findall(r'"([^"]{25,})"', t) if in_case(ln)]
    if len(set(qs)) >= 2:
        ok("at least two quotations from the case support the classification")
    else:
        bad('westrum.md needs at least two exact quotations (in double quotes, 25+ characters) from the case file')
else:
    bad("westrum.md not found (run setup.sh)")

# 3. improvements
imp = read_csv("improvements.csv")
good = 0
for i, r in enumerate(imp, 1):
    action = (r.get("action") or "").strip()
    owner = (r.get("owner") or "").strip()
    measure = (r.get("measure") or "").strip()
    try:
        days = int((r.get("days") or "").strip())
    except ValueError:
        days = 0
    dim = (r.get("dimension") or "").strip().lower()
    problems = []
    if dim not in want:
        problems.append("dimension must be one of the CALMS words")
    if len(action.split()) < 8:
        problems.append("action needs at least 8 words")
    if not owner:
        problems.append("owner is empty")
    if not 1 <= days <= 90:
        problems.append("days must be 1 to 90 (doable within one quarter)")
    if len(measure.split()) < 4:
        problems.append("measure needs at least 4 words (how will you know it worked)")
    if problems:
        bad(f"improvement {i}: " + "; ".join(problems))
    else:
        good += 1
if good >= 3:
    ok(f"{good} actionable improvements within one quarter")
else:
    bad(f"at least 3 complete improvements are needed (found {good})")
if len({(r.get('dimension') or '').strip().lower() for r in imp}) >= 2:
    ok("improvements cover at least two dimensions")
else:
    bad("improvements should cover at least two different CALMS dimensions")

sys.exit(1 if fails else 0)
