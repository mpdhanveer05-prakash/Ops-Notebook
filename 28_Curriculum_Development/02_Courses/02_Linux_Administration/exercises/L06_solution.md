# C02-L06 Practical assignment: reference solution

Open only after you have a complete answer of your own. Commands are for rocky1 after C02-LAB06; outputs are illustrative.

```bash
# 1. Human accounts
getent passwd | awk -F: '$3>=1000 && $3<60000 {print $1": "$5}'
for u in learner asha ravi lena; do id "$u"; sudo passwd -S "$u"; sudo lastlog -u "$u" | tail -n 1; sudo -l -U "$u" | tail -n 2; done

# 2. UID 0, wheel, root
awk -F: '$3==0' /etc/passwd                      # root:x:0:0:root:/root:/bin/bash  (only root)
getent group wheel                               # wheel:x:10:learner
sudo passwd -S root                              # root LK ... (Password locked.)

# 3. Meera
sudo useradd -m -s /bin/bash -c "Meera Iyer" meera
sudo groupadd -f support && sudo usermod -aG support meera
cat > /tmp/support-journal <<'EOF'
# BB-2241: support may read the Brewbase service journals
%support ALL=(root) /usr/bin/journalctl --no-pager -u brewbase-web.service, /usr/bin/journalctl --no-pager -u brewbase-orders.service
EOF
sudo visudo -cf /tmp/support-journal
sudo install -o root -g root -m 0440 /tmp/support-journal /etc/sudoers.d/support-journal
sudo visudo -c
sudo -l -U meera /usr/bin/journalctl --no-pager -u brewbase-web.service; echo $?   # prints the command, 0
sudo -l -U meera /usr/bin/journalctl -u ssh; echo $?                               # 1 (refused)

# 4. Orphaned files
sudo find / -xdev -nouser -ls 2>/dev/null
```

**Example table**

| Account | Full name | Groups | Password | Last login | sudo |
|---|---|---|---|---|---|
| learner | C02 Learner | learner, wheel | set | today, pts/0 | ALL (wheel) |
| asha | Asha Rao | asha, ops | must change | never | restart brewbase-web/orders |
| ravi | Ravi Menon | ravi, ops | must change | never | restart brewbase-web/orders |
| lena | Lena Okafor | lena, dev | must change | never | none |
| meera | Meera Iyer | meera, support | (to be set, must change) | never | journalctl for the two units |

**Recommendations (examples):** (1) asha, ravi and lena have never logged in: confirm start dates and expire unused accounts after 30 days. (2) `learner` has full `wheel` rights: acceptable for the lab administrator, but production servers should have named administrators only. (3) Keep each sudo rule in its own drop-in with a ticket reference, and review `/etc/sudoers.d` quarterly.

## Marking notes

- The table must come from the server, include every UID ≥ 1000 except `nobody`, and no system accounts.
- Meera's rule must use full paths and exact arguments, be mode 0440, and the refused example must exit 1. Accept a rule without `--no-pager` only if the learner explains the pager risk.
- `find -nouser` may legitimately print nothing; "nothing found" with the command shown is a correct answer, plus a plan (reassign with `chown`, or archive and delete).
- Common error: counting `nobody` (65534) as a human account.
