# C01-L18 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: getting the timeline right</summary>

Write the timeline *while* you work, not afterwards. Before each command, glance at the clock (`date +%H:%M` in the terminal works too) and write `HH:MM <command>: <the one line of output that matters>`. Entries that say "checked layer 2: healthy" are useful too: they show what you ruled out and when. The first entry is the symptom you reproduced; the last is the host browser showing the menu.
</details>

<details><summary>Hint 2: when the first fix "does not work"</summary>

There are always two faults. If you fixed one and the page still does not load, that is expected: re-test from the user's side and go back to layer 1. Note in your timeline that the symptom persisted after the first fix; it is an important fact for the note.
</details>

<details><summary>Hint 3: which layer does a cause belong to?</summary>

Put the cause on the layer where the wrong *condition* is, not where you first noticed it. A database file owned by root is a data-layer cause even though you noticed it at the process layer (restart loop). A full disk is an operating-system cause even though the message comes from the application's `FATAL` line. Section 7.6 of the lesson lists each fault with its layer.
</details>

<details><summary>Hint 4: evidence that counts</summary>

For each cause, quote the command and the key line of its output, for example `df -h /var/lib/brewbase-mini` → `... 14M 14M 0 100% /var/lib/brewbase-mini`, or the `FATAL` line from `journalctl -u brewbase-mini`. "The service was down" is a symptom; "systemctl status showed inactive (dead) and is-enabled said disabled" is evidence.
</details>

<details><summary>Hint 5: prevention ideas</summary>

For each cause, ask: what would have stopped it happening, or told us before a customer did? Typical answers are a procedure step (a checklist item after a database restore), an automated check (compare the listening port with the documented one after each deploy), an alert (data disk above 80%, `/healthz` not 200 for one minute), or a design change (the export job cleans up its temporary file even when it fails). Phrase them as actions for the system or the process, not for a person to "be more careful".
</details>

<details><summary>Hint 6: the runbook</summary>

Turn the lesson's checklist table (section 4.3) into numbered steps for brewbase-mini specifically: real paths (`/var/lib/brewbase-mini`, `/etc/brewbase-mini/brewbase.env`), the real service name, and for each step "healthy looks like ..." and "if not: ...". Test every command in your VM as you write it; a runbook with a typo fails exactly when someone tired relies on it.
</details>
