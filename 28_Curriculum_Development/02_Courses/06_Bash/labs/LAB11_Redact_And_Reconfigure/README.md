# C06-LAB11 Redact and reconfigure

> Lesson: [C06-L11 Stream editing with sed](../../lessons/L11_Stream_Editing_With_Sed.md) · Tier: `local-vm` · Cost: free · About 60 minutes · Status: draft (setup, solution, check and cleanup run locally in Git Bash with GNU sed 4.9; not yet run on the course VMs or in CI)

## Objective

Write two sed-based tools: `redact.sh`, a filter that masks personal data and secrets in Brewbase logs, and `set-config.sh`, an idempotent INI editor.

## Environment and cost

ubu1 or rocky1 (or the in-browser terminal). Free. Work directory `~/c06-lab11`. The checker uses `python3` (configparser) to parse your config output.

## Prerequisites

C06-L11 sections 4.2-4.8 and 7.7-7.8; C06-L09 for patterns.

## Tools and versions

| Tool | Version written against |
|---|---|
| GNU sed | 4.9 (Ubuntu 24.04), 4.8 (Rocky 9) |
| ShellCheck | 0.9.0 (Ubuntu), EPEL on Rocky - installed by `setup.sh` |
| Python 3 | checker only |

## What you will build

```text
~/c06-lab11/
├── sample.log            9 tricky log lines
├── sample.redacted       what redact.sh must turn them into
├── configs/a.ini b.ini c.ini   three starting states of an orders-api config
├── redact.sh             you write: stdin -> stdout filter
└── set-config.sh         you write: set-config.sh FILE
```

## The specification

**redact.sh** reads standard input and writes standard output, replacing:

- bearer tokens - the word `bearer` in any case, then spaces, `=` or `:`, then the token - with the word as written plus ` [REDACTED-TOKEN]` (so `bearer=abc==` becomes `bearer [REDACTED-TOKEN]`);
- email addresses with `[REDACTED-EMAIL]`;
- card-like numbers - 13 to 19 digits, optionally grouped in fours by single spaces or dashes - with `[REDACTED-CARD]`, without touching order IDs (`BB-938274`), dates, IP addresses or short numbers.

**set-config.sh FILE** makes sure `workers = 4` and `timeout = 30` are set in `[server]` and `ttl = 60` in `[cache]`: change existing keys (any spacing around `=`), add missing keys right after the section header, add a missing section at the end. Never touch other sections, comments (`;timeout = 30` stays), or other keys. Running it again must not change the file. Leave no `.bak` files behind, or keep exactly one - your choice; document it.

## Steps

1. `bash setup.sh`. *Why:* identical samples for everyone.
2. Draft the email rule first and test: `sed -E 's/.../[REDACTED-EMAIL]/g' sample.log | diff sample.redacted -`. Add the token and card rules one at a time; the diff shrinks as you go.
3. Put the rules in `redact.sh` (`exec sed -E -e "$rule1" -e "$rule2" ...`).
4. For `set-config.sh`, write a `set_key SECTION KEY VALUE` function from lesson section 7.7 and call it three times.
5. Test on copies: `cp configs/b.ini /tmp/t.ini; for i in 1 2 3; do bash set-config.sh /tmp/t.ini; sha256sum /tmp/t.ini; done`.
6. `bash check.sh` from the lab folder.

## Validation

`check.sh` compares `redact.sh` output byte for byte with `sample.redacted` and with five hidden lines (another address format, a token with `~`, a 15-digit card, a spaced card followed by a comma, and a line that must not change), greps for surviving addresses, runs `set-config.sh` three times on each variant and compares checksums, parses each result with `configparser` in strict mode (duplicate keys fail), checks `[database]` keys in `c.ini` and the comment in `b.ini`, and runs ShellCheck on both scripts.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Card rule eats part of `2026-11-10` or `BB-123456` | No boundary on the left | Capture a non-digit/letter/dash or `^` before the number and put it back with `\1` |
| Two cards on one line, second not redacted | The rule consumed the separator both cards needed | Separate them by more than one character in tests, or run the rule twice |
| `configparser` reports a duplicate | Key appended instead of changed | Check for the key *inside the section range* before adding |
| `a.ini` still has `  timeout   =   5` | Pattern requires the key at column 1 | Allow leading blanks: `^[[:space:]]*timeout[[:space:]]*=` |
| `[database] workers` changed in `c.ini` | Substitution without a range | Prefix with `/^\[server\]/,/^\[/` |

## Cleanup

`bash cleanup.sh`; `bash check.sh --cleaned`.

## Stretch goals

- Add IPv4 redaction behind a `--ip` option.
- Make `set-config.sh` take `SECTION.KEY=VALUE` arguments and a `--dry-run` that prints a diff.
- Measure `redact.sh` on the LAB10 access log (200,000 lines) with `time`.
