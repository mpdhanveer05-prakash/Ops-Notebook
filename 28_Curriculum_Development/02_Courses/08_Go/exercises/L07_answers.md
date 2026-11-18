# L07 Knowledge Check — Answers

## Question 1
**Correct answer: D** — 130

By convention, when a process is killed by a signal N, the exit code is 128 + N. SIGINT has signal number 2, so the exit code is 128 + 2 = 130. The shell uses this convention: `echo $?` after Ctrl-C typically shows 130.

## Question 2
**Correct answer: C** — PersistentFlags()

`PersistentFlags()` returns a FlagSet whose flags are inherited by all subcommands. `Flags()` defines flags local to that specific command only. There is no `GlobalFlags` or `SharedFlags` method in cobra.

## Question 3
**Correct answer: B** — The flag, because it is the most explicit user action.

Flags are the highest precedence because they represent the user's explicit runtime instruction. Environment variables are pre-set at the shell level. Config files are persistent but coarser. Defaults are fallbacks.

## Question 4
**Correct answer: B** — stdout

Programs write data output to stdout so it can be piped to other programs (`tool | jq`, `tool | grep`). Error messages go to stderr so they appear in the terminal but do not corrupt the pipeline.

## Question 5
**Correct answer: B** — Is cancelled when the process receives SIGINT.

`signal.NotifyContext` returns a context derived from the parent. When SIGINT arrives, the context's Done channel is closed and `ctx.Err()` returns `context.Canceled`. Any function that respects the context (HTTP calls, selects on `ctx.Done()`) will stop.

## Question 6
**Correct answer: B** — Non-flag arguments remaining after parsing.

After `flag.Parse()`, `flag.Args()` returns `os.Args[1:]` after all flag arguments are consumed. For example, with `cmd --verbose file1 file2`, after parsing `--verbose`, `flag.Args()` returns `["file1", "file2"]`.

## Question 7
**Correct answer: B** — RunE — it returns an error that cobra handles and propagates.

`Run` has signature `func(cmd *cobra.Command, args []string)` — no return value. If your function fails, you must call `os.Exit` explicitly. `RunE` has signature `func(...) error`; cobra prints the error and exits non-zero automatically, keeping your code clean.

## Question 8
**Correct answer: C** — os/signal

`signal.NotifyContext` is in the `os/signal` package. The `os` package provides `os.Interrupt` (the signal value), but the `NotifyContext` function that wraps it into a context is in `os/signal`.
