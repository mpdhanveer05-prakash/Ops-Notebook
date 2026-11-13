# C05-L09 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: structure</summary>

Write one helper `git(repo, *args)` that runs `["git", "-C", str(repo), *args]` with `capture_output=True, text=True, check=True, timeout=10` and returns stdout. Everything else calls it. `-C` makes Git act as if started in that directory, so you do not need `cwd=`.
</details>

<details><summary>Hint 2: one error type</summary>

Inside the helper, catch `CalledProcessError` and `TimeoutExpired` and raise your own `GitError` with `e.stderr.strip()` as the message. `main()` then needs a single `except GitError` that prints the message and returns 3.
</details>

<details><summary>Hint 3: reading porcelain output</summary>

Each line of `git status --porcelain=v1` is two status characters, a space and the path: ` M app.txt`, `?? new.txt`. `line[3:]` is the path. An empty output means a clean working copy.
</details>

<details><summary>Hint 4: exit codes</summary>

Let `main()` return the code and finish the file with `sys.exit(main())`. Check the directory (exit 2) and `shutil.which("git")` (exit 3) before running any command.
</details>

<details><summary>Hint 5: testing without breaking your real repository</summary>

`git init -b main /tmp/demo`, create a file, `git add` and `git commit` (with `-c user.name=... -c user.email=...` if Git asks who you are). Then edit, switch branches with `git switch -c feature`, and run your script after each step.
</details>
