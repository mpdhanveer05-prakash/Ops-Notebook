# ADR-002: Close the open SSH door and move secrets to a secret store

## Status

Accepted (2026-11-13), owner: platform-engineer. Addresses R01, R02 and R03.

## Context

SSH is open to the whole internet with one key shared by three people, and the database, queue and signing secrets sit in a plaintext file that is also in git history. This is the largest **security** exposure, and the fix costs engineering time rather than money. The trade-off is **security** against **operational excellence** speed: engineers will lose the convenience of "ssh from anywhere with the shared key".

## Decision

1. Each engineer gets a personal key; the shared key is revoked.
2. SSH is allowed only from a bastion host or the provider's session-based access tool, not from `0.0.0.0/0`; MFA is required for every cloud login.
3. Secrets move to the provider's secret store and are injected at start-up; the old values are rotated because they were exposed in git history.
4. Internal ports (5432, 5672, 15672, 3000) are bound to localhost or removed from the host port mappings.

## Consequences

- Positive: access is attributable to a person; a leaked repo no longer yields live credentials; one firewall mistake cannot expose the database.
- Negative: a one-time setup effort of a day or two; a small cost for the secret store and possibly a bastion; engineers must change habits; the deploy script needs access to the secret store.
- New dependency: if the secret store is unreachable at start-up, the application will not start; mitigated by a documented break-glass procedure.

## Rejected alternatives

- Allow-list SSH by office IP addresses only: cheap and quick, but engineers work from home and mobile networks, so the list drifts and gets widened; no per-person attribution. Kept as an extra layer.
- A full VPN solution: strong, but more to run and pay for than a three-person team needs at this stage.
- Keep the `.env` file and just fix its file permissions: reduces casual reading but leaves the secrets in git history and on disk snapshots.
