# L02 Knowledge Check — Answers

## Question 1
**Correct answer: C** — false

The zero value of `bool` is `false`. Every Go variable is always initialized to its zero value: int→0, string→"", bool→false, pointer→nil, slice→nil, map→nil.

## Question 2
**Correct answer: B** — append may return a different underlying array if capacity is exceeded; you must reassign.

When the slice has capacity to spare, append extends it in-place. When it does not, Go allocates a new, larger array, copies the data and returns a slice pointing to the new array. The caller must always use the returned value (`names = append(names, ...)`), because the returned slice may point to a completely different location in memory.

## Question 3
**Correct answer: C** — Returns v as the zero value for the map's value type and ok as false.

The comma-ok idiom distinguishes "key is absent" from "key maps to the zero value". If `m` is `map[string]int` and "key" is absent, `v` is `0` and `ok` is `false`. Without the second variable (`v := m["key"]`), absent keys silently return the zero value.

## Question 4
**Correct answer: B** — The program panics with "assignment to entry in nil map".

A `var m map[string]int` declaration initializes `m` to `nil`, not to an empty map. Reading a nil map is safe (returns zero values), but writing to it panics. Use `m := make(map[string]int)` or `m := map[string]int{}`.

## Question 5
**Correct answer: B** — Once each, in last-in-first-out (LIFO) order.

Each deferred call runs exactly once when the surrounding function returns (or when a panic unwinds the stack). If multiple defers are registered, they run in reverse order: the last defer declared runs first.

## Question 6
**Correct answer: C** — `while i < 10 { }`

Go has no `while` keyword. The equivalent is `for i < 10 { }`. All three of the other forms are valid Go: a traditional C-style for loop, a condition-only for (while), and an infinite loop `for { }`.

## Question 7
**Correct answer: C** — `a[1]` becomes 99.

`b := a[1:4]` creates a slice that starts at index 1 of `a`. So `b[0]` is the same memory location as `a[1]`. Writing `b[0] = 99` modifies `a[1]`. This aliasing is a common source of bugs when developers expect a sub-slice to be a copy.

## Question 8
**Correct answer: B** — strconv

`strconv.Itoa(n)` converts an `int` to a `string`. `strconv.Atoi(s)` converts a `string` to an `int` and returns an error if the conversion fails. The `fmt` package can also produce strings (`fmt.Sprintf("%d", n)`), but `strconv` is the idiomatic choice for simple numeric conversions because it has no formatting overhead.
