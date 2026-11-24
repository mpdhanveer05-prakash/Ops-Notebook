---
lesson: C18-L15
type: answers
---

# L15 Answers — Troubleshooting boot, storage, and database access failures

**Q1.** A Brewbase VM is in state "Provisioning failed." Boot diagnostics are blank. What is the first tool to use and what does it reveal?

Use the serial console (`az serial-console connect`). Unlike boot diagnostics screenshots, the serial console provides an interactive session into the VM's serial port. It shows kernel messages, systemd unit failures, and login prompts even when networking is not available.

**Q2.** A VM boots but `/data` is not mounted. The engineer checks `/etc/fstab` and finds the entry references a UUID that does not exist on the disk. What happened and how is it fixed?

The data disk was detached and reattached (or replaced), and the new disk has a different UUID. The old UUID in `/etc/fstab` causes the mount to fail silently or hang boot if the `nofail` option is absent. Fix: use `blkid` to get the new disk's UUID, update `/etc/fstab` with the correct UUID, and add the `nofail` option to prevent future boot failures if the disk is unavailable.

**Q3.** `az storage blob download` returns HTTP 403. The managed identity has `Storage Blob Data Reader` on the container. What else could cause 403?

The storage account firewall has a default deny rule, and the VM's subnet or IP address is not in the allowed-network list. Even with the correct RBAC role, all requests are blocked at the network layer before reaching the RBAC check. Add the VM's subnet to the storage account network rules.

**Q4.** PostgreSQL returns `FATAL: password authentication failed`. The engineer verified the password is correct. What two Azure-layer issues could cause this error?

1. The public network access on the Flexible Server is disabled and the private endpoint or VNet integration is not correctly configured, so the connection is being rejected at the network layer before authentication (the error message can still say "password failed" for security reasons).
2. The user's IP is blocked by the server's firewall rules, causing the same authentication-failure-style error rather than a network timeout.
