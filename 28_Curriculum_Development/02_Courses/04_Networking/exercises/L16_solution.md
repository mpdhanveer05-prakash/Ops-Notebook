# L16 Practical Assignment — Reference Solution

## Full command sequence

```bash
# 1. Create the deploy user on ubu1
sudo adduser deploy

# 2. Generate the key pair on your host
ssh-keygen -t ed25519 -f ~/.ssh/deploy_key -C "brewbase-deploy"

# 3. Copy the public key to ubu1
ssh-copy-id -i ~/.ssh/deploy_key.pub deploy@<ubu1-ip>

# 4. Disable password auth for deploy in sshd_config on ubu1
sudo tee -a /etc/ssh/sshd_config <<'EOF'

Match User deploy
    PasswordAuthentication no
EOF
sudo systemctl restart ssh

# 5. Write ~/.ssh/config on your host
cat >> ~/.ssh/config <<'EOF'

Host ubu1-deploy
    HostName <ubu1-ip>
    User deploy
    IdentityFile ~/.ssh/deploy_key
EOF
chmod 600 ~/.ssh/config

# 6. Test key-based login
ssh ubu1-deploy hostname

# 7. Open the port forward
ssh -NfL 9000:localhost:22 ubu1-deploy

# 8. Connect through the forward
ssh -p 9000 deploy@localhost

# 9. Verify password auth is blocked
ssh -o PubkeyAuthentication=no -o PasswordAuthentication=yes deploy@<ubu1-ip>
# Expected: Permission denied (publickey)
```

## Marking notes

| Criterion | Check |
|-----------|-------|
| `ssh ubu1-deploy` works without password | Run it and confirm no password prompt |
| Tunnel forward works | `ssh -p 9000 deploy@localhost` succeeds |
| Password auth refused | `ssh -o PubkeyAuthentication=no` returns `Permission denied` |
| `~/.ssh/config` has correct entry | `cat ~/.ssh/config` shows the Host block |
| `authorized_keys` has correct key | `ssh deploy@ubu1 cat ~/.ssh/authorized_keys` matches `deploy_key.pub` |

## Common issues

- **`deploy` user has no home directory:** `adduser` creates it; `useradd` without `-m` does not.
- **sshd_config change has no effect:** forgot `sudo systemctl restart ssh`.
- **`known_hosts` conflict:** if you connect twice from different IPs the host key entry path may differ. Run `ssh-keygen -R <ubu1-ip>` and reconnect.
