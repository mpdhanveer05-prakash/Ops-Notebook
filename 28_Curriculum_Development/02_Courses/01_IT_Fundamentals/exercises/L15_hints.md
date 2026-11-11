# C01-L15 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: where to run the GRANT</summary>

A `GRANT` on a table only works while you are connected to the database that contains the table. Run your file as the superuser with the database named: `sudo -u postgres psql -d brewbase -f ~/c01-lab15/reader.sql`. If the `postgres` user cannot read your home folder, copy the file to `/tmp` first. Three statements are enough: create the login role, allow it to connect, allow it to select from one table.
</details>

<details><summary>Hint 2: connecting with a connection string</summary>

The pattern is `postgresql://USER@HOST:PORT/DATABASE`. Put it in double quotes after `psql` and add `-c "..."` to run one statement. Leave the password out of the string; `psql` will ask for it. To capture a command and its errors in a file, append `>> reader-proof.txt 2>&1`, and write the command itself into the file first with `echo`.
</details>

<details><summary>Hint 3: which two errors to expect</summary>

The `UPDATE` fails because the role has no `UPDATE` privilege on the table. The `CREATE TABLE` fails because, since PostgreSQL 15, ordinary users may not create objects in the `public` schema of a database they do not own. Both messages start with `ERROR:  permission denied for`.
</details>

<details><summary>Hint 4: the connection budget</summary>

Write it as an inequality. Available to applications: 100 - 3 = 97. Required headroom: 15. So all application connections together must be at most 97 - 15. The workers use a fixed 3 × 4. The remaining connections are shared by 5 + 2 copies with the same pool size `p`. Solve for the largest whole number `p`, then check by adding everything up.
</details>

<details><summary>Hint 5: organising the runbook</summary>

Use section 5.2 of the lesson. A table with columns "message", "layer", "evidence commands" and "fix" fits on one page. Split the messages into two groups first: those that come from the operating system or network (PostgreSQL never saw the connection) and those that start with `FATAL:` (PostgreSQL did). End every fix with the same verification: connect exactly as the application does.
</details>

<details><summary>Hint 6: choosing a store</summary>

Look at the shape of the data: a count, per shop, per minute, over time. Which family is built for numbers at timestamps with labels? Also think about what happens to the orders database if a dashboard recalculates 30 days of counts from raw orders every time someone opens it.
</details>
