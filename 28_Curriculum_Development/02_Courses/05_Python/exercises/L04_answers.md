# C05-L04 Knowledge check: answers

1. A **set** (`approved = set(approved_list)`, built once). `name in approved` takes roughly constant time because a set hashes its items; `name in approved_list` compares against items one by one, so 10,000 checks against 5,000 names can mean tens of millions of comparisons. (Objective 1.)

2. `{}` creates an empty **dictionary**; `set()` creates an empty set (there is no literal for an empty set). Missing from monitoring: `set(inventory) - set(monitoring)`, or `sorted(set(inventory) - set(monitoring))` for stable output.

3. `a` and `b` are `[1, 2, 3]` (one list, two names); `c` is `[1, 2]` (an independent copy). In the second case `copy()` is **shallow**: `y` is a new outer list but its item, the inner list `["a"]`, is the same object as in `x`, so `x` becomes `[["a", "b"]]`. Prevent it with `copy.deepcopy(x)`, or by not mutating shared inner objects.

4. (a) `[h["name"] for h in hosts if h["env"] == "prod"]` gives `['a', 'c']`.
   (b) `{h["name"]: h["env"] for h in hosts}` gives `{'a': 'prod', 'b': 'dev', 'c': 'prod'}`.
   (c) `sum(1 for h in hosts if h["env"] == "prod")` gives `2` (or `len([...])` of (a)).

5. `sorted(jobs, key=lambda j: (-j["priority"], j["name"]))`. The negative priority reverses the numeric order; the name stays ascending. (`reverse=True` would reverse both criteria.)

6. `[('b', 2), ('c', 2)]`. It is only safe if the input order is fixed: when counts tie, `most_common` keeps the order in which items were first seen, so a different input order (or building from a set) can swap `b` and `c`. For a reproducible test sort explicitly: `sorted(counts.items(), key=lambda kv: (-kv[1], kv[0]))[:2]`.

7. The second call returns `['x', 'y']`: the default list is created once, at definition time, and shared by all calls without an argument. Fix:
   ```python
   def add(name, hosts=None):
       if hosts is None:
           hosts = []
       hosts.append(name)
       return hosts
   ```

8. The two operating systems tie at 11 hosts, and `most_common(1)` (or `max`) picks the first one it saw, which depends on the order of the inventory or on set iteration order on each machine. Break the tie in the key, for example `max(counts, key=lambda os_name: (counts[os_name], os_name))` or the `(-count, name)` sort, so that the same input always gives the same answer.

9. `"qa" in by_env` only tests membership and returns `False`; `by_env` is unchanged. `by_env["qa"]` reads a missing key, and `defaultdict` **creates** it with an empty list, so the expression is falsy (empty list) but `by_env` now contains `{'qa': []}`, and a later `"qa" in by_env` would be `True`. To ask "was it seen?" use `in`.
