#!/usr/bin/env python3
"""summarise.py - validate Brewbase Compose and Kubernetes manifests and summarise them (C05-LAB10).

Usage: summarise.py MANIFEST_DIR --schemas SCHEMA_DIR [--output FILE]
Prints a JSON summary (stdout or FILE) and one line per schema error on stderr.
Exit codes: 0 all documents valid, 1 schema errors found, 2 unreadable input.
"""
import argparse
import json
import sys
from pathlib import Path

import yaml
from jsonschema import Draft202012Validator


def json_path(parts):
    """['spec', 'containers', 0, 'image'] -> 'spec.containers[0].image'"""
    out = ""
    for p in parts:
        out += f"[{p}]" if isinstance(p, int) else (f".{p}" if out else str(p))
    return out or "(document)"


def split_image(image):
    """'host:5000/team/app:1.2' -> ('host:5000/team/app', '1.2'); no tag means 'latest'."""
    if image is None:
        return None, None
    name, _, digest = image.partition("@")
    last = name.rsplit("/", 1)[-1]
    if ":" in last:
        repo, tag = name.rsplit(":", 1)
    else:
        repo, tag = name, "latest"
    return repo, tag


def compose_services(doc):
    for name, svc in (doc.get("services") or {}).items():
        env = svc.get("environment") or {}
        env_names = sorted(env) if isinstance(env, dict) else sorted(e.split("=", 1)[0] for e in env)
        ports = sorted(int(str(p).split(":")[-1]) for p in svc.get("ports", []))
        yield f"compose/{name}", svc.get("image"), ports, env_names


def k8s_services(doc):
    if doc.get("kind") != "Deployment":
        return
    containers = doc.get("spec", {}).get("template", {}).get("spec", {}).get("containers", [])
    for c in containers:
        ports = sorted(p.get("containerPort") for p in c.get("ports", []))
        env_names = sorted(e.get("name") for e in c.get("env", []))
        yield f"k8s/{doc['metadata']['name']}/{c.get('name')}", c.get("image"), ports, env_names


def load_validators(schema_dir):
    v = {}
    for key in ("compose", "deployment", "service"):
        schema = json.loads((schema_dir / f"{key}.schema.json").read_text(encoding="utf-8"))
        Draft202012Validator.check_schema(schema)
        v[key] = Draft202012Validator(schema)
    return v


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("manifests", type=Path)
    ap.add_argument("--schemas", type=Path, required=True)
    ap.add_argument("--output", type=Path)
    a = ap.parse_args(argv)

    validators = load_validators(a.schemas)
    services, errors = {}, []
    for path in sorted(a.manifests.rglob("*.yaml")):
        rel = path.relative_to(a.manifests).as_posix()
        try:
            docs = list(yaml.safe_load_all(path.read_text(encoding="utf-8")))
        except yaml.YAMLError as e:
            print(f"{rel}: cannot parse YAML: {e}", file=sys.stderr)
            return 2
        for index, doc in enumerate(docs):
            if doc is None:
                continue
            if "services" in doc:
                kind, extract = "compose", compose_services
            elif doc.get("kind") == "Deployment":
                kind, extract = "deployment", k8s_services
            elif doc.get("kind") == "Service":
                kind, extract = "service", None
            else:
                errors.append({"file": rel, "document": index, "path": "(document)", "message": "unknown document type"})
                continue
            for err in sorted(validators[kind].iter_errors(doc), key=lambda e: list(e.absolute_path)):
                errors.append({"file": rel, "document": index,
                               "path": json_path(err.absolute_path), "message": err.message})
            for key, image, ports, env_names in (extract(doc) if extract else []):
                repo, tag = split_image(image)
                services[key] = {"file": rel, "image": repo, "tag": tag, "ports": ports, "env": env_names}

    summary = {
        "services": services,
        "latest_tagged": sorted(k for k, s in services.items() if s["tag"] == "latest"),
        "errors": errors,
    }
    text = json.dumps(summary, indent=2, sort_keys=True) + "\n"
    if a.output:
        a.output.write_text(text, encoding="utf-8")
    else:
        sys.stdout.write(text)
    for e in errors:
        print(f"{e['file']}#{e['document']}: {e['path']}: {e['message']}", file=sys.stderr)
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
