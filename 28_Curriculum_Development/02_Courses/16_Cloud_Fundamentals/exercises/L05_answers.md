# C16-L05 Cloud virtual machines and cloud-init bootstrapping: knowledge check answers

1. **(b) `#cloud-config`.** That exact first line tells cloud-init to parse the file as YAML configuration. `#!/bin/bash` makes cloud-init run the file as a script (a different feature, harder to validate); the other two are not recognised.

2. **(c) Burstable.** Idle most of the day and busy briefly is exactly the profile that earns credits while idle and spends them at peak. Memory-optimised, GPU and storage-optimised families add cost for resources the workload does not need.

3. **Credits.** A burstable instance has a baseline (for example 20 percent of a vCPU) that it may use all the time. Below the baseline it banks credits; above it, it spends them. A workload that needs 60 percent all day spends 40 points more than it earns, so the balance falls to zero and the instance is throttled to the baseline: it gets about a third of the CPU it needs (20 of 60), so jobs take roughly three times longer and latency rises "mysteriously". Fix: a general-purpose size (non-burstable), or a bigger burstable size whose baseline covers the average. Some providers offer an "unlimited" mode that keeps bursting and bills the extra; check the documentation.

4. **Tokens and SSRF.** An SSRF flaw usually lets an attacker control the URL of a simple `GET` made by your application. Token-based access needs a `PUT` first and a custom header on the second request, which that kind of bug normally cannot produce, and the token response travels a limited number of network hops. A defence independent of metadata: least-privilege identity for the VM (a stolen credential then does little), allow-listing the hosts the application may fetch, and blocking link-local addresses in outbound filters. Any one of these with a reason is acceptable.

5. **Stopped VM over the weekend.** The boot disk (GB-months) and the reserved public IPv4 address keep billing; compute does not (on Azure only if the state is *deallocated*, not merely shut down inside the OS). To stop all billing: delete the VM, then delete its disks, any snapshots and release the address; confirm with the provider's CLI or billing view. Hedge: confirm on the provider's pricing page.

6. **`done` but curl times out.** In order: (1) the cloud firewall (security group) allows 80 from your address and the VM has a public address or a route; (2) the host firewall (`sudo ufw status`, `sudo nft list ruleset`) allows 80; (3) the service binds to a reachable address (`ss -ltn` shows `0.0.0.0:80`, not `127.0.0.1:80`). A timeout (not "refused") points first at firewalls, routes or addressing.

7. **Firewall fragment.**
   ```yaml
   runcmd:
     - [ufw, allow, "80/tcp"]
     - [ufw, allow, "22/tcp"]   # only if you use SSH over the network
     - [ufw, --force, enable]
   ```
   The allow rules come first and `enable` last, with `--force` so that no confirmation question blocks the boot. Port 22 must also be allowed if you use SSH over the network, or you lock yourself out.

8. **Access methods.** SSH keys: simple, but they are files that get copied, need port 22 and are hard to offboard. OS-level identity login (for example Google Cloud OS Login): cloud identity and MFA map to Linux accounts, central offboarding, audit. Agent-based sessions (Session Manager, Azure Bastion, IAP-style tunnels): no inbound port, identity-based and logged, but need an agent and permissions. For production, choose identity-based or agent-based access and close port 22 (or restrict it by source), because access follows a person's identity and can be revoked in one place.
