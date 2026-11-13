"""Print facts about a brewctl wheel for check.sh: package data, entry point, leaked tests."""

import sys
import zipfile

z = zipfile.ZipFile(sys.argv[1])
names = z.namelist()
print("defaults" if "brewctl/defaults.toml" in names else "no-defaults")
ep = [n for n in names if n.endswith(".dist-info/entry_points.txt")]
print("entry" if ep and "brewctl = brewctl.cli:main" in z.read(ep[0]).decode() else "no-entry")
print("tests-leaked" if any(n.startswith("tests/") for n in names) else "no-tests")
