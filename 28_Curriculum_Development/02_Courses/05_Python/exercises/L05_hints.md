# C05-L05 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: extracting the date from the file name</summary>

Check the shape first: `filename.startswith("backup-")` and `filename.endswith(".tar.gz")`. The date digits are what remains between them: `filename[len("backup-"):-len(".tar.gz")]`. They must be eight characters and `isdigit()`. Then `date(int(d[:4]), int(d[4:6]), int(d[6:]))`. That constructor raises `ValueError` for impossible dates such as month 13, so wrap it in `try`/`except ValueError` and return `None`.
</details>

<details><summary>Hint 2: age and newest</summary>

Subtracting two `date` objects gives a `timedelta`; its `.days` is the whole-day count. For `newest_age`, build a list of the dates that are not `None` (a generator expression inside a list comprehension works), return `None` if it is empty, otherwise `max(dates)`. Remember `today` is a parameter, not `date.today()`.
</details>

<details><summary>Hint 3: judge</summary>

Most severe first, with `>=`: `if age is None or age >= crit_days: return 2, "CRITICAL"`, then the warning test, then OK. Check that `judge(2)` is WARNING and `judge(4)` is CRITICAL: those are the boundaries.
</details>

<details><summary>Hint 4: the script</summary>

`main(argv)` takes the argument list and returns the exit code; `if __name__ == "__main__": sys.exit(main(sys.argv[1:]))`. Test the directory with `os.path.isdir`. Print the state first on the line. Make test folders by creating empty files named with dates 0, 3 and 5 days ago: `date.today() - timedelta(days=3)` formatted with `strftime("%Y%m%d")`.
</details>

<details><summary>Hint 5: proving there is no side effect on import</summary>

`python3 -c "import backup_checks"` must print nothing. If it prints, you have top-level code to move into a function.
</details>
