# C05-L02 Knowledge check: answers

1. a) `<class 'float'>`: `/` always returns a float, even for `3 / 1` (which is `3.0`). b) `555`: multiplying a string repeats it. c) `8`: `int("007")` is `7`; leading zeros are fine in text conversion. d) `True`: any non-empty string is true, including the text `"False"`. To read a boolean setting, compare the text: `value.lower() in ("1", "true", "yes")`.

2. **b).** `req.split()[1]` splits on whitespace and takes the second field, `/api/orders`. a) gives `'/api/orders HTTP/1.1'` (and relies on the method being four letters long). c) gives `'api/orders HTTP/1.1'`. d) `strip` removes any of the *characters* `P`, `O`, `S`, `T` and space from both ends, not the word; here it returns `'/api/orders HTTP/1.1'`.

3. `"a  b".split()` gives `['a', 'b']`: any run of whitespace is one separator and empty pieces are dropped. `"a  b".split(" ")` gives `['a', '', 'b']`: each single space separates, so two spaces produce an empty piece. `df -h` pads columns with varying numbers of spaces, so use `split()`.

4. `TypeError: '>' not supported between instances of 'str' and 'int'`, because `parts[6]` is the text `' 0.012'`. Convert at the boundary: `latency = float(parts[6])` (`float` ignores the surrounding spaces).

5. `print(f"{name:<15} {n:>7,} req {rate:6.1%} errors")` prints `orders-api       12,345 req   3.5% errors`. (`:>7,` right-aligns `12,345` in seven characters; `:6.1%` multiplies by 100 and shows one decimal and a percent sign in six characters. Any widths that reproduce the requested line are fine.)

6. `threshold_ms = int(os.environ.get("THRESHOLD", "500"))`. If the variable is unset, the default `"500"` is converted; if it is `"fast"`, `int()` raises `ValueError: invalid literal for int() with base 10: 'fast'` on the first line, naming the bad value.

7. The size field is most likely `-`, which NGINX writes when no response body was sent (or the line is malformed, for example truncated). Handle it explicitly: `size = 0 if text == "-" else int(text)`; or check `text.isdigit()` first and count the line as malformed if not (C05-L07 and C05-L08 show a fuller approach with exceptions).

8. Length counts different things. `str` length counts characters: six. The UTF-8 encoding uses one byte for each ASCII character and two bytes for `ü` (`\xc3\xbc`), so the `bytes` object has seven bytes.
