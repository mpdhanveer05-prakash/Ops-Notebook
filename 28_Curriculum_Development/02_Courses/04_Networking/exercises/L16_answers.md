# L16 Knowledge Check — Answers

## Question 1
**Correct answer: C**
The client verifies the server's identity when the server presents its public host key at the start of the connection. The client checks this key against `~/.ssh/known_hosts`. This happens *before* the key exchange and *before* the user authenticates — it is the very first trust decision.

## Question 2
**Correct answer: B**
The server stores authorised public keys in `~/.ssh/authorized_keys` inside the user's home directory. Option A is the server's *own* host key (not user keys). Option C is the *client's* record of trusted server keys. Option D is the daemon configuration file.

## Question 3
**Correct answer: B**
`-L 8080:api.internal:80` means "bind port 8080 on my local machine; when anything connects to it, forward the traffic through the SSH connection to the host `api.internal` port 80, as seen from `jump.example.com`'s network."

## Question 4
**Correct answer: B**
`-N` tells SSH not to execute a remote command or open an interactive shell. Without `-N`, SSH would open a shell *and* set up the forward; with `-N` it only sets up the forward and waits. This is the correct flag when you want a tunnel in the foreground or background without a terminal.

## Question 5
**Correct answer: B**
The host-key-changed warning can indicate a man-in-the-middle attack. The safe response is to verify independently (cloud console, another admin, the system's audit log) before trusting or clearing the warning. Option A removes the warning without verification — dangerous. Option C disables host-key checking entirely — never acceptable for real servers.

## Question 6
**Correct answer: C**
`ProxyJump` instructs the SSH client to first connect to the named host (the bastion), then use that connection as a tunnel to open the second SSH connection to the final target. The bastion is a relay; it never decrypts the second connection and never sees your private key.

## Question 7
**Correct answer: C**
SSH enforces strict file permissions on private keys. Mode `644` means the group and other users can read the key; SSH considers this unsafe and refuses with a "bad permissions" or "unprotected private key file" error. Fix: `chmod 600 ~/.ssh/id_ed25519`.

## Question 8
**Correct answer: C**
`ssh-copy-id` is the purpose-built tool for copying public keys to remote `authorized_keys` files. It creates the directory, sets correct permissions and appends (not overwrites) the key. Option B copies the *private* key — never do this.
