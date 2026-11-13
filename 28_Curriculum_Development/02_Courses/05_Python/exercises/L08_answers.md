# C05-L08 Knowledge check: answers

1. Output (verified with CPython 3.13):

   ```text
   ok
   done
   5.0
   zero
   done
   None
   ```

   For `f(2)` the `try` block finishes without an exception, so `else` prints `ok`; `finally` prints `done`; the function returns `5.0`. For `f(0)` the `ZeroDivisionError` is caught, `zero` is printed and `r` is `None`; `else` is skipped; `finally` still runs; the function returns `None`.

2. Any two of: Ctrl+C no longer stops the script (a bare `except` also catches `KeyboardInterrupt`); a `sys.exit(2)` inside the block is swallowed (`SystemExit`); typos and bugs (`NameError`, `TypeError`) are hidden so the script appears to work; real failures (permission denied, full disk, unreadable input) vanish, so the script can exit 0 with an empty or partial result and monitoring stays green; there is no log of what went wrong, so nobody can diagnose it later.

3. It prints `something failed`. Python tries the `except` clauses top to bottom and runs the first that matches; `FileNotFoundError` is a child of `Exception`, so the first clause already matches and the second is unreachable. Put the narrower exception first: `except FileNotFoundError:` then, if needed, a broader one. (Better still, drop the broad `except Exception` here.)

4. What: a `KeyError: 'port'`, so the dictionary returned by `load("cfg.json")` has no key `port`. Where: line 6, in `port()`, the line `return int(cfg["port"])`. First line of your own code to open: `q4.py` line 6, then look at line 7 to see which file was passed. The bug is probably the data (`cfg.json` lacks `port`) or a missing check that reports it clearly (a `ConfigError("port is missing from cfg.json")`), not Python.

5. Output:

   ```text
   WARNING:b
   DEBUG:c
   ```

   `a` is missing because the logger `x` has no level of its own, so it inherits the root logger's default level `WARNING`; `log.info` is below that and is dropped before any handler sees it. `log.warning("b")` passes. After `log.setLevel(logging.DEBUG)` the logger `x` itself lets `DEBUG` through, and the root handler created by `basicConfig` has no level of its own, so `c` is printed. (Verified with CPython 3.13.)

6. A sensible policy: 0 = all backups good; 1 = some backups missing or damaged (the check worked and found a problem); 2 = the manifest cannot be read (the check could not do its job). The third differs because "I looked and it is bad" and "I could not look" call for different responses (restore from another copy versus fix the verifier or its inputs), and because a script that treats "cannot read the manifest" as "zero backups to check" would report success. `main` should catch the specific manifest exception, log the cause at CRITICAL, return 2, and return 1 only when the verification loop counted failures; the last line is `sys.exit(main())`.

7. (b) `raise PortError("bad port") from exc`. It raises the new exception and links the original `ValueError` as its cause, so the traceback shows both. (a) also chains implicitly but with the misleading text "During handling of the above exception, another exception occurred"; (c) returns an exception object instead of raising it; (d) is a nonsense handler.

8. `python3 -m pdb -c "break average" -c continue avg.py` (or add `breakpoint()` inside `average` and run normally). Commands: `n` runs the current line and stops at the next in this function; `s` steps into a function call on the current line; `p values` prints a variable; `c` continues to the next breakpoint. `l` lists the source, `w` shows the call stack, `q` quits.

9. A library is used by many programs, each of which wants its own destinations, levels and formats. If a library calls `basicConfig`, it takes that decision away from the application (or silently does nothing if the application configured logging first, and then confuses the reader). `getLogger(__name__)` gives the library a named source whose records the application's handlers receive; the application configures handlers once in `main`.

10. A `StreamHandler` (standard error) with level `INFO` and a short `Formatter`; a `FileHandler` with a JSON `Formatter` and level `DEBUG` (or no handler level); both attached to the root logger (or to your application's logger). The logger itself must be set to `DEBUG`, the lowest level any handler should see, because the logger's level is checked first: with the logger at `INFO`, the file would never receive `DEBUG` records.
