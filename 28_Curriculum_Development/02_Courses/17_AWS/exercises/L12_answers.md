# C17-L12 — EBS: volumes, snapshots and encryption: Knowledge Check Answers

1. **gp3 decouples IOPS from size**: every gp3 volume gets 3000 IOPS baseline regardless of GB, configurable up to 16000; gp2 gives 3 IOPS/GB (minimum 100, burst to 3000 for < 1 TB), so a 10 GB gp2 volume gets only 100 IOPS. gp3 is ~20% cheaper per GB and is the default for all new volumes.

2. **Moving between AZs**: (1) Create a snapshot of the volume. (2) Wait for `completed`. (3) Create a new volume in the target AZ from the snapshot (`--availability-zone ap-south-1b --snapshot-id snap-xxx`). EBS volumes are AZ-bound; a snapshot is the transfer mechanism.

3. **Incremental snapshot**: Only changed blocks since the last snapshot are stored. First snapshot = full copy of all used blocks; subsequent = delta blocks only. Cost is proportional to blocks changed, not provisioned size. Deleting an intermediate snapshot does not break the chain — AWS restructures references automatically.

4. **KMS key used**: The account's default AWS-managed key for EBS (`aws/ebs`). EBS Encryption by Default applies this key automatically unless a CMK is explicitly specified at creation time.

5. **Cost of encryption**: No additional storage or throughput charge; encryption/decryption is in host hardware. KMS API calls cost $0.03/10,000 requests if using a CMK — a few cents/month. The `aws/ebs` managed key has no KMS charge.

6. **Snapshot sizes**: First snapshot = 40 GB (used blocks only, not empty blocks). Second snapshot = 5 GB (changed blocks only since the first). Total stored = 45 GB across two snapshots.

7. **DLM retain=7, 8th snapshot created**: DLM deletes the oldest (8th) snapshot automatically, maintaining exactly 7. This ensures predictable cost and prevents unbounded accumulation.

8. **`nofail` in /etc/fstab**: Without it, a missing or detached EBS volume causes the instance to hang indefinitely at boot — it becomes unreachable via SSH or SSM. `nofail` lets the OS continue booting even if the mount fails.
