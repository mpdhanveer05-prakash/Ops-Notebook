# L08 Knowledge Check — Answers

## Question 1
**Correct answer: B** — The field is ignored; it stays at the zero value.

Unexported fields (lowercase first letter) are invisible to `encoding/json` and all reflection-based packages. The decoder finds no exported field named `timeout`, so the JSON value is silently discarded. The field remains at its zero value (`0` for `time.Duration`). This is one of the most common silent misconfiguration bugs in Go.

## Question 2
**Correct answer: B** — Return an error if the input JSON contains a key not in the target struct.

`DisallowUnknownFields` changes the decoder's default behaviour from "silently ignore unknown keys" to "return an error naming the unknown key". This catches typos in config files immediately at startup.

## Question 3
**Correct answer: C** — float64

YAML scalars that look like numbers are decoded into `float64` when the target is `interface{}`. This is consistent with how JavaScript and most JSON decoders work. It means `timeout: 5` becomes `float64(5)`, not `int(5)` or `time.Duration(5)`.

## Question 4
**Correct answer: B** — The scanner returns false from Scan() and scanner.Err() returns bufio.ErrTooLong.

When the scanner encounters a token longer than its buffer, it sets an internal error and returns false from `Scan()`. If you do not check `scanner.Err()` after the loop, you silently stop reading the file and process only the data before the long line — a silent data loss bug.

## Question 5
**Correct answer: A** — `json:"field,omitempty"`

`omitempty` omits the field if it equals the zero value for its type (0, "", false, nil, empty slice/map). This reduces JSON payload size for optional fields.

## Question 6
**Correct answer: B** — Excludes the field from both JSON marshaling and unmarshaling.

`json:"-"` is the convention for fields that must not appear in JSON at all — typically internal fields that would be confusing or sensitive if serialised. The literal key `"-"` can still be used with `json:"-,"` (note the comma).

## Question 7
**Correct answer: C** — fs.SkipDir

Returning `fs.SkipDir` from the walk function when `d.IsDir()` is true tells `WalkDir` to skip that entire directory tree. `fs.SkipAll` (Go 1.20+) skips all remaining files and directories including siblings.

## Question 8
**Correct answer: B** — `json.NewDecoder(body).Decode(&v)`

`json.NewDecoder` reads from the response body stream without loading it all into memory first. `.Decode(&v)` reads exactly one JSON value from the stream. `json.Unmarshal` requires the entire input as a `[]byte`, which means reading the whole body first with `io.ReadAll`.
