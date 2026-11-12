# C02-L03 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: creating the file</summary>

Any editor works. With `nano ~/oncall-shell-cheatsheet.md`: type or paste, Ctrl+O then Enter saves, Ctrl+X exits. To copy a command's output into the file without retyping it, use `>>`, which appends: `type ls cd echo systemctl >> ~/oncall-shell-cheatsheet.md` (redirection is taught properly in C02-L05).
</details>

<details><summary>Hint 2: "Where am I?"</summary>

Think about the four things the prompt shows (user, host, directory) plus the terminal device: there is a command for each. One of them is a builtin.
</details>

<details><summary>Hint 3: journalctl</summary>

`whatis journalctl` shows its section. In `man journalctl`, search with `/lines` and press `n` until you reach the option that shows the most recent entries. For the configuration file, `apropos journald` lists every page about the journal daemon; the configuration format is in the file-formats section.
</details>

<details><summary>Hint 4: the recovery table</summary>

Section 4.8 of the lesson has seven situations. Write each in your own words as "what you see" and "what you press", and test each one on ubu1 before you write it down (the garbled terminal: `printf '\033(0'`, then `reset`).
</details>

<details><summary>Hint 5: history tricks</summary>

Section 4.7: arrows, Ctrl+R, `history N`, `!!`, `!number`, `!$`, and the leading-space behaviour on Ubuntu. Pick five and give a real example for each, such as `sudo !!` after a "Permission denied".
</details>
