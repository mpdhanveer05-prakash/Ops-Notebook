# C07-L04 Variables, types and operators: knowledge check answers

1. **b) `53`.** The left operand is text, so `+` joins strings: the number 3 becomes `"3"`. With a number on the left (`3 + '5'`) the result is `8`; with an explicit cast (`[int]'5' + 3`) it is `8`.

2. **a) Both are correct.** `$role -in $roles` has the value on the left; `$roles -contains $role` has the collection on the left. They answer the same question with the sides swapped. `-eq` with a collection filters it and does not test membership, so (d) is wrong.

3. `2`, `4`, `False`, `True`.
   - `[int]2.5` is **2**: casts round to the nearest even number when exactly halfway ("banker's rounding").
   - `[math]::Round(3.5)` is **4**: 3.5 is halfway between 3 and 4, and the even one is 4.
   - `'7.6.10' -gt '7.6.9'` is **False**: as text the characters are compared left to right, and `'1'` sorts before `'9'`.
   - `[version]'7.6.10' -gt [version]'7.6.9'` is **True**: versions compare part by part as numbers (10 is greater than 9).

4. With a collection on the left, `-eq` **filters**: `$arr -eq $null` returns the elements equal to `$null`, here the single `$null` element, not `True` or `False`. A lone `$null` result is falsy in an `if`, so the test gives the wrong answer for a non-empty array and is unreliable for any array. With `$null` on the left, the comparison is a scalar test and returns a Boolean (`$null -eq $arr` is `False`). `@(0)` in an `if` is **false**: a one-element array takes the truth of its element, and 0 is false (`@(0,0)` would be true). Use `.Count -gt 0` for "has items".

5. `Import-Csv` returns text, so `$_.Version -lt '7.6'` compares **strings**. Examples that fail: `'7.10.1' -lt '7.6'` is `True` (wrong: 7.10.1 is newer), and `'10.0' -lt '7.6'` is `True`. Correct: `Where-Object { [version]$_.Version -lt [version]'7.6' }`. Credit for noting that a bad value such as `'7.x'` makes the cast throw, so for untrusted data use `[version]::TryParse` first.

6. `7.x` is not a valid version (it must be at least `major.minor` with numbers), and `2026-02-30` is not a real date (February has no 30th). The address and role are fine. Report both:
   ```powershell
   $problems = [System.Collections.Generic.List[string]]::new()
   $v = $null; if (-not [version]::TryParse($versionText, [ref]$v)) { $problems.Add("version '$versionText' is invalid") }
   $d = [datetime]::MinValue
   $inv = [Globalization.CultureInfo]::InvariantCulture
   if (-not [datetime]::TryParseExact($dateText, 'yyyy-MM-dd', $inv, 'None', [ref]$d)) { $problems.Add("commissioned '$dateText' is not a real date") }
   $problems -join '; '
   ```
   The point is not to stop at the first failure.

7. ```powershell
   $counter = 0
   function Add-One { $counter = $counter + 1 }    # creates a LOCAL $counter (starts from the outer value, then shadows it)
   Add-One; $counter                                # still 0
   ```
   Assignment inside a function creates a variable in the function's scope; the outer one is untouched. Approaches: (a) **return** the new value and assign it in the caller: `function Add-One { param($n) $n + 1 }; $counter = Add-One $counter`; (b) name the scope: `function Add-One { $script:counter++ }` (acceptable for script-wide state, less clear in larger code). Credit (a) as the better design.

8. ```powershell
   '{0:N2} {1:P0}' -f 1234.567, 0.256
   ```
   Result: `1,234.57 26%` (recorded on the authoring machine, whose culture uses a comma for thousands and a point for decimals; other cultures differ).

9. `$h[1]` returns `db`: an ordered dictionary can be indexed by position as well as by key. `$h.Keys -join ','` returns `web01,db01` (the order written). With a plain `@{}` the order is not guaranteed, and `$h[1]` would look up the **key** `1` (not the second item) and return `$null`.
