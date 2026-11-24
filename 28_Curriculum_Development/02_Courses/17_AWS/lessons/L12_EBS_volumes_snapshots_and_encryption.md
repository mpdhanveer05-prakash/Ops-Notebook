---
id: C17-L12
title: "EBS volumes, snapshots and golden AMIs"
course: C17
module: C17-M3
lesson_number: 12
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Elastic Block Store (EBS) is AWS's persistent block storage service, providing durable volumes for EC2 instances. Unlike instance store (which is lost when an instance stops), EBS volumes survive instance termination and can be detached and reattached to different instances. For Brewbase, EBS volumes store the database data directory, application logs, and any state that must persist across container restarts when running on EC2.

This lesson covers EBS volume types, sizing, encryption, snapshots, and the DLM (Data Lifecycle Manager) for automated backups.

## 2. Prerequisites

- Completed C17-L11 (EC2 instances and ASGs)
- Understanding of KMS from C17-L02 (encryption at rest uses KMS CMKs)

## 3. Learning objectives

- Choose the right EBS volume type (gp3, io2, st1, sc1) for a given workload
- Create an encrypted EBS volume and attach it to an EC2 instance
- Create a snapshot and restore a volume from it
- Configure a DLM lifecycle policy for automated daily snapshots with retention

## 4. Conceptual explanation

### EBS volume types

| Type | Category | IOPS | Throughput | Use case |
|---|---|---|---|---|
| `gp3` | SSD | 3000–16000 (configurable) | 125–1000 MB/s | Root volumes, general workloads, Brewbase default |
| `gp2` | SSD | 3 IOPS/GB (burst to 3000) | Up to 250 MB/s | Legacy (use gp3 instead) |
| `io2 Block Express` | SSD | Up to 256,000 | Up to 4000 MB/s | High-performance databases, latency-sensitive |
| `st1` | HDD | 500 baseline / 500 burst | 500 MB/s | Sequential throughput workloads (log processing, data warehouse) |
| `sc1` | HDD | 250 baseline / 250 burst | 250 MB/s | Cold storage, infrequently accessed data |

**gp3 vs gp2 key difference**: gp3 decouples IOPS from storage size — you can provision 3000 IOPS on a 1 GB volume, whereas gp2 gives only 3 IOPS/GB (3 IOPS for 1 GB). gp3 is cheaper by ~20% and always the default for new volumes.

### EBS encryption

EBS volumes can be encrypted at rest using AWS-managed keys (`aws/ebs`) or customer-managed KMS keys (CMKs). Encryption:
- Encrypts data at rest and in transit between the instance and the EBS volume
- Is transparent to the OS and application — no code changes needed
- Can be enforced account-wide by enabling "EBS Encryption by Default" in EC2 settings

For Brewbase, all EBS volumes use the account default KMS key, enforced by the account-level setting.

### Snapshots

An EBS snapshot is a point-in-time backup of a volume stored in S3 (managed by AWS, not your S3 bucket). Snapshots are incremental — the first snapshot is a full copy, subsequent snapshots store only changed blocks. You can:
- Create a new volume from a snapshot (in any AZ, any size ≥ original)
- Copy a snapshot to another region for disaster recovery
- Share a snapshot with another account

### Data Lifecycle Manager (DLM)

DLM automates the creation, retention, and deletion of EBS snapshots and EBS-backed AMIs. Define a lifecycle policy with:
- **Target**: volumes with specific tags
- **Schedule**: daily, weekly, etc.
- **Retain**: number of snapshots to keep (older ones are deleted automatically)

**Brewbase DLM policy**: daily at 03:00 UTC, retain 7 snapshots, target all volumes tagged `Project=brewbase`.

### Key terms

| Term | Definition |
|---|---|
| EBS | Elastic Block Store — persistent block storage volumes for EC2 instances |
| gp3 | The current default EBS SSD volume type; IOPS and throughput are configured independently of size |
| io2 | High-performance SSD for latency-sensitive databases; Multi-Attach capable |
| Snapshot | A point-in-time backup of an EBS volume, stored as incremental blocks in S3 |
| DLM | Data Lifecycle Manager — AWS service for automating EBS snapshot creation and retention |
| Multi-Attach | An io2 feature that allows the same volume to be attached to multiple EC2 instances in the same AZ simultaneously |
| Encryption by Default | An EC2 account-level setting that encrypts all new EBS volumes automatically using the default KMS key |

## 5. Architecture and working principles

```mermaid
%% C17-D04 — Brewbase VPC topology (reference — see L06)
flowchart LR
    EC2["EC2 App Instance\nap-south-1a"]
    gp3["gp3 Volume\n20 GB encrypted\n3000 IOPS"]
    Snapshot["EBS Snapshot\nS3 (managed)"]
    DLM["DLM Policy\nDaily 03:00 UTC\nRetain 7"]
    NewVol["Restored Volume\nap-south-1b\n(from snapshot)"]

    EC2 -->|"block I/O"| gp3
    gp3 -->|"snapshot"| Snapshot
    DLM -->|"automates"| Snapshot
    Snapshot -->|"restore to new AZ"| NewVol
```

## 6. Real-world engineering examples

**gp2 to gp3 migration saves 20%**: Brewbase's legacy EBS volumes use gp2, which ties IOPS to size (100 GB = 300 IOPS). Migrating to gp3 decouples IOPS from size — the same 100 GB volume gets 3000 IOPS (10× more) at a 20% lower cost per GB. Migration is online (no downtime): `aws ec2 modify-volume --volume-type gp3`.

**Snapshot for region failover**: Brewbase takes a daily snapshot of the production RDS data EBS volume. After a region outage, the snapshot is copied to ap-southeast-1 and restored to a new volume, bringing the RDS instance back up in a different region with less than 24 hours of data loss (RPO = 24 hours).

## 7. Technical demonstration

```bash
# Enable EBS Encryption by Default for all new volumes in this account
aws ec2 enable-ebs-encryption-by-default --profile brewbase-lab

# Create an encrypted gp3 volume with custom IOPS
VOL_ID=$(aws ec2 create-volume \
  --availability-zone ap-south-1a \
  --size 20 \
  --volume-type gp3 \
  --iops 3000 \
  --throughput 125 \
  --encrypted \
  --tag-specifications 'ResourceType=volume,Tags=[{Key=Name,Value=brewbase-data},{Key=Project,Value=brewbase}]' \
  --query 'VolumeId' --output text \
  --profile brewbase-lab)
echo "Volume: $VOL_ID"

# Attach to a running instance (replace $INSTANCE_ID with your instance)
aws ec2 attach-volume \
  --volume-id $VOL_ID \
  --instance-id $INSTANCE_ID \
  --device /dev/xvdf \
  --profile brewbase-lab

# Inside the instance: format and mount the new volume
# sudo mkfs.ext4 /dev/xvdf
# sudo mkdir /data
# sudo mount /dev/xvdf /data
# echo '/dev/xvdf /data ext4 defaults,nofail 0 2' | sudo tee -a /etc/fstab

# Create a snapshot
SNAP_ID=$(aws ec2 create-snapshot \
  --volume-id $VOL_ID \
  --description "Brewbase data volume daily backup" \
  --tag-specifications 'ResourceType=snapshot,Tags=[{Key=Name,Value=brewbase-data-snap},{Key=Project,Value=brewbase}]' \
  --query 'SnapshotId' --output text \
  --profile brewbase-lab)
echo "Snapshot: $SNAP_ID"

# Wait for snapshot to complete
aws ec2 wait snapshot-completed --snapshot-ids $SNAP_ID --profile brewbase-lab

# Restore from snapshot to a new volume in a different AZ
NEW_VOL=$(aws ec2 create-volume \
  --availability-zone ap-south-1b \
  --snapshot-id $SNAP_ID \
  --volume-type gp3 \
  --encrypted \
  --query 'VolumeId' --output text \
  --profile brewbase-lab)
echo "Restored volume: $NEW_VOL"

# Create a DLM lifecycle policy
aws dlm create-lifecycle-policy \
  --description "Brewbase daily EBS snapshots" \
  --state ENABLED \
  --execution-role-arn "arn:aws:iam::$(aws sts get-caller-identity --query Account --output text):role/AWSDataLifecycleManagerDefaultRole" \
  --policy-details '{
    "PolicyType": "EBS_SNAPSHOT_MANAGEMENT",
    "ResourceTypes": ["VOLUME"],
    "TargetTags": [{"Key": "Project", "Value": "brewbase"}],
    "Schedules": [{
      "Name": "Daily 03:00 UTC",
      "CreateRule": {"Interval": 24, "IntervalUnit": "HOURS", "Times": ["03:00"]},
      "RetainRule": {"Count": 7},
      "TagsToAdd": [{"Key": "SnapshotType", "Value": "DLM-daily"}],
      "CopyTags": true
    }]
  }' \
  --profile brewbase-lab
```

## 8. Hands-on lab

See [LAB12 — Attach, format and snapshot an EBS volume](../labs/LAB12_Attach_format_and_snapshot_an_EBS_volume/README.md) for the full instructions.

Lab summary:
- Create an encrypted gp3 volume (20 GB, 3000 IOPS)
- Attach it to the lab instance, format with ext4, mount, and write test data
- Take a snapshot and verify it reaches `completed` state
- Restore the snapshot to a new volume in a different AZ and verify the data is present
- Set up a DLM lifecycle policy for daily automated snapshots

## 9. Common mistakes and troubleshooting
- **Not using `nofail` in /etc/fstab**: If an EBS volume fails to mount at boot (e.g. it was detached), the instance hangs at the mount step without `nofail`. Always add `nofail` for data volumes in `/etc/fstab`.
- **Snapshots are not immediate full backups**: The first snapshot copies all data; subsequent snapshots are incremental. If you need a snapshot for a quick restore, the snapshot must have reached `completed` status before you restore from it.
- **Forgetting the AZ constraint**: An EBS volume can only be attached to instances in the same AZ. To move a volume to a different AZ, create a snapshot and restore a new volume in the target AZ.
- **Not encrypting EBS volumes for production**: Enable "EBS Encryption by Default" at the account level. It costs nothing extra (encryption/decryption is handled by hardware), and prevents compliance violations from unencrypted data at rest.
- **Keeping unlimited snapshots without DLM**: Manual snapshots accumulate and incur storage costs ($0.05/GB/month). Without a DLM or cleanup policy, an account can accumulate thousands of snapshots. Always attach a retention policy.

## 10. Best practices

- **Use gp3 for all new volumes**: It is cheaper than gp2 and allows independent IOPS/throughput tuning. Migrate existing gp2 volumes with `aws ec2 modify-volume --volume-type gp3` (online, no downtime).
- **Enable EBS Encryption by Default at the account level**: One-time setting that ensures all new volumes (including root volumes) are encrypted without requiring engineers to remember per-volume settings.
- **Tag volumes and snapshots**: Include `Project`, `Environment`, and `Owner` tags on all volumes and snapshots. DLM can copy tags from volumes to their snapshots automatically.
- **Automate snapshots with DLM**: Configure a DLM policy with daily snapshots and 7-day retention for all production volumes tagged `Project=brewbase`. DLM is free; you only pay for snapshot storage.
- **Store snapshots in a different region for DR**: For business-critical data, configure DLM or a Lambda function to copy completed snapshots to a secondary region (ap-southeast-1 for Brewbase's DR target).

## 11. Knowledge check

1. **What is the difference between gp3 and gp2 IOPS provisioning?**

<details><summary>Answer</summary>
gp2 IOPS are tied to volume size: 3 IOPS/GB with a baseline of 100 and burst to 3000 (for volumes < 1 TB). A 10 GB gp2 volume gets only 100 IOPS. gp3 decouples IOPS from size: every gp3 volume gets a baseline of 3000 IOPS regardless of size, up to 16000 IOPS when explicitly provisioned. gp3 is also ~20% cheaper per GB than gp2, making it the preferred choice for all new volumes.
</details>

2. **You need to move an EBS volume from ap-south-1a to ap-south-1b. What is the process?**

<details><summary>Answer</summary>
(1) Create a snapshot of the volume in ap-south-1a. (2) Wait for the snapshot to reach `completed` status. (3) Create a new volume in ap-south-1b from the snapshot (`--availability-zone ap-south-1b --snapshot-id snap-xxx`). EBS volumes are AZ-bound and cannot be moved directly; a snapshot is the transfer mechanism between AZs (or regions).
</details>

3. **What is an incremental snapshot? How does it affect storage cost?**

<details><summary>Answer</summary>
An incremental snapshot only stores the blocks that changed since the previous snapshot. The first snapshot copies all blocks (full backup). Each subsequent snapshot stores only the delta. This means storage cost is proportional to the amount of data changed, not the full volume size. Even if you delete an intermediate snapshot, AWS restructures the incremental chain so the remaining snapshots still reference the correct blocks; no data is lost.
</details>

4. **EBS Encryption by Default is enabled at account level. A developer creates a new 100 GB gp3 volume. Which KMS key is used?**

<details><summary>Answer</summary>
The account's default KMS key for EBS (`aws/ebs` — the AWS-managed key). When EBS Encryption by Default is enabled, all new volumes use this key unless a specific CMK is explicitly provided at creation time. The `aws/ebs` key is free to use (no charge for the managed key itself) but cannot be customized or used across accounts. For cross-account sharing or custom key rotation policies, specify a CMK instead.
</details>

5. **What is the cost of EBS encryption for a 100 GB gp3 volume?**

<details><summary>Answer</summary>
No additional charge. EBS encryption is performed by hardware in the host server (AES-256). The only cost is for the KMS API calls if using a CMK: KMS charges $0.03 per 10,000 API calls, which at typical I/O rates amounts to a few cents per month. The `aws/ebs` managed key has no additional KMS charge. The EBS storage itself is charged at the standard gp3 rate ($0.08/GB/month in ap-south-1).
</details>

6. **You take a snapshot of a 100 GB volume that has 40 GB of data. How large is the first snapshot? How large is the second snapshot if only 5 GB changed between them?**

<details><summary>Answer</summary>
The first snapshot is 40 GB (only the blocks that contain data, not empty blocks). The second snapshot is 5 GB (only the changed blocks). EBS snapshots do not copy empty blocks or unchanged blocks. This is why snapshot storage is usually much smaller than the provisioned volume size, and why incremental snapshots are cost-effective for volumes with relatively small daily changes.
</details>

7. **A DLM policy runs at 03:00 UTC with a retain count of 7. What happens to the oldest snapshot when the 8th snapshot is created?**

<details><summary>Answer</summary>
DLM automatically deletes the oldest snapshot (the 8th oldest) to maintain the retain count of 7. After each daily snapshot cycle, there are always exactly 7 snapshots per target volume: the most recent 7 days. The 8th (oldest) is deleted. This ensures predictable snapshot costs and prevents manual cleanup of accumulated snapshots.
</details>

8. **Why is `nofail` important in /etc/fstab for EBS data volumes?**

<details><summary>Answer</summary>
Without `nofail`, if an EBS volume is not attached when the instance boots (e.g. the volume was detached, there was an AZ issue, or the volume is being replaced), the instance will hang indefinitely at the mount step during boot and become inaccessible via SSH or SSM. The `nofail` option tells the OS to continue booting even if the volume cannot be mounted. The root volume mount is always required for boot; `nofail` is only for data volumes.
</details>

## 12. Practical assignment

1. Enable EBS Encryption by Default for your account
2. Create a 20 GB encrypted gp3 volume in ap-south-1a with `Project=brewbase` tag
3. Attach it to the lab instance as `/dev/xvdf`, format with ext4, mount to `/data`, and write a test file
4. Create a snapshot and wait for `completed`
5. Restore the snapshot to a new 20 GB volume in ap-south-1b and confirm the new volume would contain the same data

## 13. Lesson summary

- gp3 is the default EBS volume type: 3000 IOPS baseline, independent of size, 20% cheaper than gp2; use it for all new volumes
- EBS volumes are AZ-bound; to move between AZs or regions, take a snapshot and create a new volume from it
- EBS encryption is free, transparent, and should be enforced account-wide via the "Encryption by Default" setting
- Snapshots are incremental after the first; storage cost is proportional to data changed, not volume size
- DLM automates snapshot creation and retention; always use it instead of manual cleanup

## 14. Further learning

- [EBS Volume Types](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ebs-volume-types.html) — Full specification for gp3, io2, st1, sc1, and legacy types
- [EBS Encryption](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/EBSEncryption.html) — Encryption by default, CMK selection, and cross-account snapshot sharing
- [Amazon Data Lifecycle Manager](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/snapshot-lifecycle.html) — Creating lifecycle policies, retention rules, and cross-region copy
- [gp2 to gp3 Migration Guide](https://aws.amazon.com/blogs/storage/migrate-your-amazon-ebs-volumes-from-gp2-to-gp3-and-save-up-to-20-on-costs/) — Online migration with no downtime, with cost comparison
