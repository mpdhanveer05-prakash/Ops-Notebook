# L03 Knowledge Check — Answers

## Question 1
**Correct answer: B** — `HTTPChecker` satisfies `Checker` automatically because it has the required method.

Go uses structural typing: if a type has the methods listed in an interface, it satisfies that interface automatically. There is no `implements` keyword and no registration step. The compiler verifies satisfaction at the point of assignment or function call.

## Question 2
**Correct answer: B** — When the method needs to modify the receiver or the struct contains a mutex.

Value receivers receive a copy; modifications are discarded. Pointer receivers receive the address so modifications are visible to the caller. Additionally, `sync.Mutex` must not be copied after first use, so any struct embedding a mutex must use pointer receivers for all methods.

## Question 3
**Correct answer: B** — Parameters typed as interfaces allow callers to pass any conforming type; returning a concrete struct preserves full type information.

Accepting an interface (`io.Reader`, `Checker`) means callers can pass any implementation — a real file, a network connection, a fake for tests. Returning a concrete struct means callers can access exported fields and methods without a type assertion, and the API is clearer.

## Question 4
**Correct answer: B** — false, because the interface holds a type (*HTTPChecker) even though the value is nil.

An interface value is a pair (type, value). `var c Checker = (*HTTPChecker)(nil)` stores type=`*HTTPChecker`, value=`nil`. The interface itself is not nil — it has a type. Only when both the type and value slots are nil is the interface nil.

## Question 5
**Correct answer: C** — `io.Reader`

`io.Reader` has exactly one method: `Read(p []byte) (n int, err error)`. `io.ReadWriter` has two methods (Read and Write). `fmt.Stringer` has `String() string`. `bytes.Buffer` is a concrete struct, not an interface.

## Question 6
**Correct answer: C** — Any type, but inside the function you can only use operations valid for all types.

`any` is an alias for `interface{}`, so any type satisfies it. Inside a function constrained by `any`, you can only use operations defined for all types: assignment, passing to other `any`-constrained generics, and so on. You cannot use `+`, `<`, or index the value.

## Question 7
**Correct answer: B** — `ok` is false and `h` is the zero value of `HTTPChecker`.

The two-value form `h, ok := c.(T)` is the safe assertion. If `c` does not hold a `T`, `ok` is `false` and `h` is `T`'s zero value (all fields zeroed). The one-value form `h := c.(T)` panics on mismatch.

## Question 8
**Correct answer: B** — `HTTPChecker` promotes `Base`'s fields and methods but is not a subtype of `Base`.

Embedding promotes fields and methods syntactically — you can write `h.Name` instead of `h.Base.Name`. But `HTTPChecker` is not a `Base`; you cannot pass an `HTTPChecker` where a `Base` is expected. Go's polymorphism comes from interfaces, not from embedding.
