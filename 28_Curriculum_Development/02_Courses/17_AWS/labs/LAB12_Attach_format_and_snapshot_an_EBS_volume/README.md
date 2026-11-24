# LAB12 — Attach, format and snapshot an EBS volume

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid  
**Estimated cost:** 20 GB gp3 at $0.08/GB/month = ~$0.11 for 2 hours; snapshots at $0.05/GB/month ≈ $0.00 for lab duration. Total < $0.15.  
**Estimated time:** ~60 minutes  

## Objective

Enable EBS Encryption by Default, create an encrypted gp3 volume, attach it to a running EC2 instance, format and mount it, write a test file, take a snapshot, restore the snapshot to a new volume in a different AZ, and clean up.

## Prerequisites

- A running EC2 instance (`$INSTANCE_ID`) in ap-south-1a with SSM Session Manager access (from LAB11 or any prior lab)
- `brewbase-lab` CLI profile

## Steps

### Part A: Enable encryption and create the volume

1. Enable EBS Encryption by Default:
```bash
aws ec2 enable-ebs-encryption-by-default --profile brewbase-lab
aws ec2 get-ebs-encryption-by-default --profile brewbase-lab
```

2. Create the encrypted gp3 volume:
```bash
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
```

3. Confirm the volume is encrypted:
```bash
aws ec2 describe-volumes --volume-ids $VOL_ID \
  --query 'Volumes[0].{Encrypted:Encrypted,Type:VolumeType,Iops:Iops,Size:Size}' \
  --profile brewbase-lab
```

### Part B: Attach, format, and mount

4. Attach the volume to your running instance:
```bash
aws ec2 attach-volume \
  --volume-id $VOL_ID \
  --instance-id $INSTANCE_ID \
  --device /dev/xvdf \
  --profile brewbase-lab
aws ec2 wait volume-in-use --volume-ids $VOL_ID --profile brewbase-lab
echo "Volume attached"
```

5. Connect via SSM Session Manager and prepare the volume:
```bash
aws ssm start-session --target $INSTANCE_ID --profile brewbase-lab
```

Inside the session:
```bash
# Verify the device appeared
lsblk

# Format with ext4
sudo mkfs.ext4 /dev/xvdf

# Mount
sudo mkdir -p /data
sudo mount /dev/xvdf /data

# Add to fstab (nofail = keep booting if the volume is missing)
echo '/dev/xvdf /data ext4 defaults,nofail 0 2' | sudo tee -a /etc/fstab

# Write a test file
echo "Brewbase EBS lab test $(date)" | sudo tee /data/test.txt
cat /data/test.txt
exit
```

### Part C: Snapshot and restore

6. Create a snapshot:
```bash
SNAP_ID=$(aws ec2 create-snapshot \
  --volume-id $VOL_ID \
  --description "Brewbase data volume lab backup" \
  --tag-specifications 'ResourceType=snapshot,Tags=[{Key=Name,Value=brewbase-data-snap},{Key=Project,Value=brewbase}]' \
  --query 'SnapshotId' --output text \
  --profile brewbase-lab)
echo "Snapshot: $SNAP_ID"
```

7. Wait for the snapshot to complete:
```bash
aws ec2 wait snapshot-completed --snapshot-ids $SNAP_ID --profile brewbase-lab
echo "Snapshot complete"
aws ec2 describe-snapshots --snapshot-ids $SNAP_ID \
  --query 'Snapshots[0].{State:State,Size:VolumeSize,Encrypted:Encrypted}' \
  --profile brewbase-lab
```

8. Restore the snapshot to a new volume in ap-south-1b:
```bash
NEW_VOL=$(aws ec2 create-volume \
  --availability-zone ap-south-1b \
  --snapshot-id $SNAP_ID \
  --volume-type gp3 \
  --encrypted \
  --query 'VolumeId' --output text \
  --profile brewbase-lab)
echo "Restored volume: $NEW_VOL"
aws ec2 wait volume-available --volume-ids $NEW_VOL --profile brewbase-lab
echo "Restored volume ready — this volume contains the same data as the original"
```

## Validation

Success criteria:
- `get-ebs-encryption-by-default` returns `true`
- Original volume shows `Encrypted: true`, type `gp3`, IOPS `3000`, size `20`
- Snapshot state reaches `completed`
- Restored volume in ap-south-1b is `available` and matches snapshot ID

## Cleanup

```bash
# Detach original volume first
aws ec2 detach-volume --volume-id $VOL_ID --profile brewbase-lab
aws ec2 wait volume-available --volume-ids $VOL_ID --profile brewbase-lab

# Delete both volumes and the snapshot
aws ec2 delete-volume --volume-id $VOL_ID --profile brewbase-lab
aws ec2 delete-volume --volume-id $NEW_VOL --profile brewbase-lab
aws ec2 delete-snapshot --snapshot-id $SNAP_ID --profile brewbase-lab
echo "Cleanup complete"
```

## Stretch goals (optional)

1. Use `aws ec2 modify-volume --volume-type gp3 --iops 6000` to double the IOPS of the original volume while it is still attached. Observe that you do not need to detach or reboot — EBS modification is online.
2. Create a DLM lifecycle policy targeting the `Project=brewbase` tag with daily schedule and retain=7. Inspect the policy with `aws dlm get-lifecycle-policies`.
3. Copy the snapshot to ap-southeast-1 (`aws ec2 copy-snapshot --source-region ap-south-1 --source-snapshot-id $SNAP_ID --destination-region ap-southeast-1`). This simulates a cross-region DR copy.
