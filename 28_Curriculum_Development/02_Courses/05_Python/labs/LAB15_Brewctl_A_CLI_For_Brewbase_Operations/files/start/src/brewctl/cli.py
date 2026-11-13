"""brewctl command line (starter). Your job: build the parser and main() here, with logic in core.py.

Exit codes: 0 success, 1 check failed or partial failure, 2 bad input, 3 API unreachable or error.
"""

import sys


def main(argv: list[str] | None = None) -> int:
    print("brewctl: not implemented yet", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
