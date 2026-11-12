# C06-L13 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: make the quiet day fail on purpose</summary>

Create a log with no ERROR lines and run the original with `bash -x digest.sh; echo $?`. The trace and the status 1 show which stage killed it. Remember `pipefail` reports the rightmost failing stage.
</details>

<details><summary>Hint 2: normalise before you filter</summary>

`tr -d '\r' < "$log" | tr '\t' ' '` at the start of the pipeline removes both the CR and the tab problems for every later stage.
</details>

<details><summary>Hint 3: a filter that does not fail on "no match"</summary>

awk exits 0 whether or not any line matched: `awk '$2 == "ERROR" { ... }'`. To print "field 4 to the end", blank the first three fields and strip the leading spaces: `$1 = $2 = $3 = ""; sub(/^ +/, ""); print`.
</details>

<details><summary>Hint 4: the empty case</summary>

Capture the result in a variable (`digest=$( ... )`) and test `[[ -z $digest ]]` to print `no errors today`.
</details>

<details><summary>Hint 5: proving locale independence</summary>

`export LC_ALL=C` inside the script, then run `LC_ALL=en_US.UTF-8 bash digest.sh f` and `LC_ALL=C bash digest.sh f` and `diff` the outputs.
</details>
