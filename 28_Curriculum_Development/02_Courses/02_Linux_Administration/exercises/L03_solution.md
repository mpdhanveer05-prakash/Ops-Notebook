# C02-L03 Practical assignment: reference solution

Open only after you have a complete answer of your own. Outputs are examples from ubu1 (Ubuntu 24.04); terminal numbers and times differ.

```markdown
# On-call shell cheat sheet (ubu1, Ubuntu 24.04)

## 1. Where am I?
| Command  | Tells you | Output on ubu1 |
|---|---|---|
| whoami   | the user you are working as | learner |
| hostname | the machine | ubu1 |
| tty      | the terminal device (pts = SSH, tty = console) | /dev/pts/0 |
| pwd      | the current directory (a builtin) | /home/learner |

## 2. What is this command?
type ls cd echo systemctl
  ls is aliased to `ls --color=auto'
  cd is a shell builtin
  echo is a shell builtin
  systemctl is /usr/bin/systemctl
type -a shows every match; command -v is the script-safe form; which ignores aliases and builtins.

## 3. Finding help: journalctl
- whatis journalctl  ->  journalctl (1) - Print log entries from the systemd journal  (section 1)
- Last N lines: -n N  (long form --lines=N), from man journalctl
- Configuration file: journald.conf(5) -> man 5 journald.conf  (found with apropos journald)

## 4. Recovering the terminal
| What you see | Press / type |
|---|---|
| Command running forever | Ctrl+C |
| Program waiting for input (cat with no file) | Ctrl+D (careful: at an empty prompt it logs you out) |
| Need the prompt back, keep the program | Ctrl+Z, later fg (or bg); jobs lists them |
| Prompt shows > | close the quote, or Ctrl+C |
| Nothing appears when typing | Ctrl+Q (output was frozen by Ctrl+S) |
| Letters shown as symbols | reset (type it blind), or stty sane |
| SSH session frozen | Enter, then ~. |

## 5. History tricks
1. Ctrl+R then "journalctl": find the last journalctl command; Ctrl+R again for older ones.
2. sudo !!  after "Permission denied": rerun the previous command with sudo.
3. history 20 then !512: list recent commands, run number 512.
4. mkdir reports; cd !$ : reuse the last argument.
5. " export TOKEN=..." with a leading space is not saved in history (HISTCONTROL=ignoreboth), but better: never type secrets.
```

## Marking notes

- Accept `id -un` or `echo $USER` for the user, `echo $PWD` for the directory, `who am i` for the terminal.
- The `journalctl` description must come from the server (`whatis`): wording may differ slightly between systemd versions. The key facts are section 1, `-n`/`--lines`, and `journald.conf(5)`.
- The recovery table must contain the six required rows; the `>` row is a bonus.
- Common error: describing Ctrl+Z as "stops the program". It pauses it; the program still exists until it is resumed and ended or killed.
- Common error: copying outputs from a web page instead of running the commands on ubu1 (for example a `which` output showing `/bin/systemctl`).
