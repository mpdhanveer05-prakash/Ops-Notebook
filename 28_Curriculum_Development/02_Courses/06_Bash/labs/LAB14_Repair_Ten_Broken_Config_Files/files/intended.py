#!/usr/bin/env python3
"""C06-LAB14: load each repaired file and compare it with the values its author intended.

Usage: python3 intended.py DIR   -> PASS/FAIL line per file; exit status = number of failures
Uses PyYAML (a YAML 1.1 loader, like many real tools), so values that YAML 1.1 would turn into
booleans or floats must be quoted to load as intended under both YAML 1.1 and 1.2.
"""
import json
import os
import sys

import yaml

INTENDED = {
    "01-compose.yaml": {"services": {"orders": {"image": "brewbase/orders-api:1.4.2", "ports": ["8080:8080"],
                                                "environment": {"LOG_LEVEL": "info"}}}},
    "02-ci.yml": {"name": "test", "on": {"push": {"branches": ["main"]}},
                  "jobs": {"test": {"runs-on": "ubuntu-24.04",
                                    "steps": [{"uses": "actions/checkout@v4"}, {"run": "make test"}]}}},
    "03-cloud-init.yaml": {"hostname": "ubu-web1", "users": [{"name": "deploy", "groups": ["sudo"],
                                                               "shell": "/bin/bash"}], "package_update": True},
    "04-deployment.yaml": {"apiVersion": "apps/v1", "kind": "Deployment", "metadata": {"name": "orders-api"},
                           "spec": {"replicas": 3, "template": {"spec": {"containers": [
                               {"name": "orders-api", "image": "brewbase/orders-api:1.4.2"},
                               {"name": "log-shipper", "image": "brewbase/shipper:2.0"}]}}}},
    "05-package.json": {"name": "brewbase-web", "version": "1.4.2", "private": True,
                        "scripts": {"test": "vitest run", "build": "vite build"}},
    "06-settings.json": {"seasonal_menu": True, "max_items": 40},
    "07-stores.yaml": {"stores": [{"city": "Oslo", "country": "NO", "open": "07:00"},
                                  {"city": "Lisbon", "country": "PT", "open": "07:30"}]},
    "08-versions.yaml": {"runtime": {"python": "3.10", "node": 22, "api_version": "1.10"}},
    "09-motd.yaml": {"motd": "Welcome to Brewbase.\nMaintenance every Sunday 02:00-03:00 UTC.\nContact ops@example.com.\n"},
    "10-menu.json": {"items": [{"id": 1, "name": "Espresso", "price_cents": 250},
                               {"id": 2, "name": "Flat white", "price_cents": 340}], "currency": "EUR"},
}

d = sys.argv[1]
fails = 0
for name, want in INTENDED.items():
    path = os.path.join(d, name)
    try:
        with open(path, encoding="utf-8") as f:
            got = json.load(f) if name.endswith(".json") else yaml.safe_load(f)
    except Exception as e:                       # noqa: BLE001 - report any load error
        print(f"FAIL {name}: does not load: {type(e).__name__}: {str(e).splitlines()[0]}")
        fails += 1
        continue
    if got == want:
        print(f"PASS {name}: loads with the intended values")
    else:
        print(f"FAIL {name}: loads, but values differ from the intended ones: {got!r}"[:300])
        fails += 1
sys.exit(fails)
