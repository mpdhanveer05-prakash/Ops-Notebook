# L16 Practical Assignment — Hints

<details>
<summary>Hint 1 — Creating the deploy user</summary>

```bash
sudo adduser deploy
```

This creates the user, home directory and sets a password interactively. The home directory will be `/home/deploy`.
</details>

<details>
<summary>Hint 2 — Generating the key pair with a custom name</summary>

```bash
ssh-keygen -t ed25519 -f ~/.ssh/deploy_key -C "brewbase-deploy"
```

The `-f` flag sets the output file name. This creates `~/.ssh/deploy_key` (private) and `~/.ssh/deploy_key.pub` (public).
</details>

<details>
<summary>Hint 3 — Installing the public key</summary>

```bash
ssh-copy-id -i ~/.ssh/deploy_key.pub deploy@ubu1
```

You will need the `deploy` user's password for this one-time step.
</details>

<details>
<summary>Hint 4 — Disabling password authentication for a single user</summary>

In `/etc/ssh/sshd_config` add a `Match` block:

```
Match User deploy
    PasswordAuthentication no
```

Then restart: `sudo systemctl restart ssh`.
</details>

<details>
<summary>Hint 5 — The ~/.ssh/config entry</summary>

```
Host ubu1-deploy
    HostName <ubu1-ip>
    User deploy
    IdentityFile ~/.ssh/deploy_key
```

After this, `ssh ubu1-deploy` works without any extra flags.
</details>

<details>
<summary>Hint 6 — Opening the tunnel in the background</summary>

```bash
ssh -NfL 9000:localhost:22 ubu1-deploy
```

`-N` = no shell. `-f` = background. `-L 9000:localhost:22` = bind local port 9000 and forward to SSH port 22 on the remote machine (which is itself). Then test:

```bash
ssh -p 9000 deploy@localhost
```
</details>
