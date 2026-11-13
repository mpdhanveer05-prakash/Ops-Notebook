#!/usr/bin/env bash
# C05-LAB04 reference solution: writes ~/c05-lab04/answers.py.
set -euo pipefail
work="$HOME/c05-lab04"
mkdir -p "$work"
cat > "$work/answers.py" <<'PYEOF'
#!/usr/bin/env python3
"""Answer eight operational questions about the Brewbase inventory."""
from collections import Counter, defaultdict

from inventory import HOSTS, MONITORED

EOL_OS = {"ubuntu-20.04", "centos-7"}

# Q1 hosts per environment
per_env = Counter(h["env"] for h in HOSTS)
print("Q1", " ".join(f"{env}={n}" for env, n in sorted(per_env.items())))

# Q2 production hosts on an end-of-life OS
eol_prod = sorted(h["name"] for h in HOSTS if h["env"] == "prod" and h["os"] in EOL_OS)
print("Q2", ",".join(eol_prod))

# Q3 roles without any staging host
all_roles = {h["role"] for h in HOSTS}
staged_roles = {h["role"] for h in HOSTS if h["env"] == "staging"}
print("Q3", ",".join(sorted(all_roles - staged_roles)))

# Q4 three most common operating systems (ties broken by name)
os_counts = Counter(h["os"] for h in HOSTS)
top3 = sorted(os_counts.items(), key=lambda item: (-item[1], item[0]))[:3]
print("Q4", ",".join(f"{name}:{n}" for name, n in top3))

# Q5 hosts tagged pci outside production
print("Q5", ",".join(sorted(h["name"] for h in HOSTS if "pci" in h["tags"] and h["env"] != "prod")))

# Q6 production hosts per role
prod_roles = Counter(h["role"] for h in HOSTS if h["env"] == "prod")
print("Q6", " ".join(f"{role}={n}" for role, n in sorted(prod_roles.items())))

# Q7 inventory vs monitoring
names = {h["name"] for h in HOSTS}
print("Q7", "unmonitored=" + ",".join(sorted(names - MONITORED)),
      "unknown=" + ",".join(sorted(MONITORED - names)))

# Q8 least recently patched production host per role (ISO dates sort as text)
by_role = defaultdict(list)
for h in HOSTS:
    if h["env"] == "prod":
        by_role[h["role"]].append(h)
oldest = {role: min(group, key=lambda h: h["patched"]) for role, group in by_role.items()}
print("Q8", " ".join(f"{role}:{h['name']}({h['patched']})" for role, h in sorted(oldest.items())))
PYEOF
echo "Wrote $work/answers.py"
