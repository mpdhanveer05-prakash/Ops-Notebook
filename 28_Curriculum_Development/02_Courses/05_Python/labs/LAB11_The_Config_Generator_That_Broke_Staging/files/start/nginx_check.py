#!/usr/bin/env python3
"""nginx_check.py - a small offline stand-in for `nginx -t` for the files gen.py renders (C05-LAB11).

It is not a full NGINX parser. It checks what breaks these generated files in practice:
braces balance, every directive ends with ';' and has arguments, ports and counts are integers,
proxy_read_timeout is a valid NGINX time (30, 30s, 500ms, 1m), and every upstream has a server.
Usage: nginx_check.py FILE [FILE ...]   exit 0 = "syntax is ok", 1 = errors printed
"""
import re
import sys

TIME = re.compile(r"^\d+(ms|s|m|h|d)?$")
INT_ARGS = {"keepalive", "listen"}


def check(path):
    errors, depth, upstream_servers, in_upstream = [], 0, 0, False
    for n, raw in enumerate(open(path, encoding="utf-8"), 1):
        line = raw.split("#", 1)[0].strip()
        if not line:
            continue
        if line.endswith("{"):
            words = line[:-1].split()
            if words and words[0] == "upstream":
                in_upstream, upstream_servers = True, 0
            depth += 1
            continue
        if line == "}":
            depth -= 1
            if depth < 0:
                errors.append(f"{path}:{n}: unexpected '}}'")
                depth = 0
            if in_upstream and depth == 0:
                if upstream_servers == 0:
                    errors.append(f"{path}:{n}: no servers are defined in upstream")
                in_upstream = False
            continue
        if not line.endswith(";"):
            errors.append(f"{path}:{n}: directive is not terminated by ';': {line}")
            continue
        words = line[:-1].split()
        name, args = words[0], words[1:]
        if not args:
            errors.append(f"{path}:{n}: invalid number of arguments in \"{name}\" directive")
        elif name in INT_ARGS and not args[0].isdigit():
            errors.append(f"{path}:{n}: invalid value \"{args[0]}\" in \"{name}\" directive")
        elif name == "proxy_read_timeout" and not TIME.match(args[0]):
            errors.append(f"{path}:{n}: \"{name}\" directive invalid value \"{args[0]}\"")
        elif name == "server" and in_upstream:
            upstream_servers += 1
            if not re.match(r"^[\w.-]+:\d+$", args[0]):
                errors.append(f"{path}:{n}: invalid host:port \"{args[0]}\" in \"server\" directive")
    if depth != 0:
        errors.append(f"{path}: unexpected end of file, expecting \"}}\"")
    return errors


def main(paths):
    if not paths:
        print(__doc__.strip().splitlines()[-1], file=sys.stderr)
        return 2
    all_errors = [e for p in paths for e in check(p)]
    for e in all_errors:
        print(f"nginx_check: [emerg] {e}", file=sys.stderr)
    if all_errors:
        print("nginx_check: configuration file test failed", file=sys.stderr)
        return 1
    for p in paths:
        print(f"nginx_check: the configuration file {p} syntax is ok")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
