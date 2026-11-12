# C02-L24 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: the shape of the loop</summary>

`getent passwd` prints one account per line with seven fields separated by colons: name, password placeholder, UID, GID, GECOS (full name), home, shell. Read it with `while IFS=: read -r user _ uid gid gecos home shell; do ... done < <(getent passwd)` and skip lines where `uid` is below 1000 or equal to 65534.
</details>

<details><summary>Hint 2: groups and the admin group</summary>

`id -nG USER` prints all group names of a user, separated by spaces. `getent group sudo` succeeds on Ubuntu and fails on Rocky, which uses `wheel`: test which one exists once, at the top. To check membership without false matches (`ops` inside `devops`), wrap both sides in separators: `[[ " $(id -nG "$user") " == *" $admin_group "* ]]`.
</details>

<details><summary>Hint 3: why a variable set in the loop is empty afterwards</summary>

If you wrote `getent passwd | while ...; do ... done`, the loop runs in a subshell because of the pipe, and variables you set inside it disappear when it ends. Use `done < <(getent passwd)` instead, which keeps the loop in the main shell. (C06-L04 explains this in depth.)
</details>

<details><summary>Hint 4: root-only information</summary>

`$EUID` is 0 when the script runs as root. Only then read the fifth field of `getent shadow "$user"` (maximum password age). Without root, print `n/a` and a one-line note at the end. Never call `sudo` inside the report script: let the person running it decide.
</details>

<details><summary>Hint 5: testing the exit status</summary>

Create a throwaway user (`sudo useradd -m l24test && sudo usermod -aG sudo l24test` on Ubuntu, `wheel` on Rocky), run `./account-report.sh; echo $?`, expect 1 and the user named; then `sudo userdel -r l24test` and expect 0.
</details>
