# C02-L19 Practical assignment: reference solution

Open only after your own attempt. Outputs are examples.

## Policy (example)

```text
Brewbase lab SSH access policy (ubu1, rocky1)
- Only members of group ops may log in over SSH; root may not log in over SSH (use sudo; console for emergencies).
- Authentication by personal Ed25519 keys only; keys carry a passphrase and a comment "user@device".
- Access is granted by adding the public key to the user's authorized_keys and the user to ops; removed by
  deleting that key line (lost device) or removing the user from ops (leaver).
- Host keys are verified against the fingerprint read on the console before first use.
- sshd changes: drop-in in /etc/ssh/sshd_config.d, sshd -t, sshd -T check, reload, test in a new session
  while the old one stays open.
- TCP forwarding is allowed only for ops.
```

## Configuration (both VMs)

```text
# /etc/ssh/sshd_config.d/10-c02-hardening.conf   (the LAB19 baseline, unchanged)
# /etc/ssh/sshd_config.d/20-forwarding.conf
AllowTcpForwarding no
Match Group ops
    AllowTcpForwarding yes
```

```bash
sudo usermod -aG ops ravi
# ravi's public key appended to ~ravi/.ssh/authorized_keys (700/600, owner ravi)
sudo sshd -t
sudo sshd -T -C user=tom,host=x,addr=192.168.56.1 | grep allowtcpforwarding    # allowtcpforwarding no
sudo sshd -T -C user=asha,host=x,addr=192.168.56.1 | grep allowtcpforwarding   # allowtcpforwarding yes
sudo systemctl reload ssh        # rocky1: sshd
```

## Proofs (from the host)

```text
$ ssh -i ~/.ssh/id_ravi ravi@ubu1 id -un            -> ravi
$ ssh -i ~/.ssh/id_tom tom@ubu1                      -> tom@ubu1: Permission denied (publickey).
$ ssh -o PubkeyAuthentication=no asha@ubu1           -> asha@ubu1: Permission denied (publickey).
$ ssh root@ubu1                                      -> root@ubu1: Permission denied (publickey).
```

## Revocation

```bash
sudo sed -i '/ravi@laptop$/d' ~ravi/.ssh/authorized_keys
ssh -i ~/.ssh/id_ravi ravi@ubu1 true      # Permission denied (publickey).
ssh ubu1 true && echo "asha still OK"
```

## Marking notes

- Every policy statement must have a matching setting or procedure and a proof.
- `Match` must be at the end of the drop-in; `sshd -t` must pass.
- Revocation must remove exactly ravi's key line.
