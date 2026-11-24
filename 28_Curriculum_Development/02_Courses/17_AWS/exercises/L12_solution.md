# C17-L12 — EBS: volumes, snapshots and encryption: Practical Assignment Solution

## Step 1: Enable EBS Encryption by Default

```bash
aws ec2 enable-ebs-encryption-by-default --profile brewbase-lab
# Verify
aws ec2 get-ebs-encryption-by-default --query 'EbsEncryptionByDefault' --profile brewbase-lab
# Expected: true
```

## Step 2: Create the encrypted gp3 volume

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

# Confirm it is encrypted
aws ec2 describe-volumes --volume-ids $VOL_ID \
  --query 'Volumes[0].{Encrypted:Encrypted,KmsKeyId:KmsKeyId,Type:VolumeType,Iops:Iops}' \
  --profile brewbase-lab
```

## Step 3: Attach, format, mount, and write a test file

```bash
# Attach to the lab instance (replace $INSTANCE_ID with your running instance)
aws ec2 attach-volume \
  --volume-id $VOL_ID \
  --instance-id $INSTANCE_ID \
  --device /dev/xvdf \
  --profile brewbase-lab

# Wait for the volume to be in-use
aws ec2 wait volume-in-use --volume-ids $VOL_ID --profile brewbase-lab
echo "Volume attached"

# Inside the instance via SSM Session Manager:
#   sudo mkfs.ext4 /dev/xvdf
#   sudo mkdir -p /data
#   sudo mount /dev/xvdf /data
#   echo '/dev/xvdf /data ext4 defaults,nofail 0 2' | sudo tee -a /etc/fstab
#   echo "Brewbase EBS test $(date)" | sudo tee /data/test.txt
#   cat /data/test.txt
```

## Step 4: Create a snapshot and verify completion

```bash
SNAP_ID=$(aws ec2 create-snapshot \
  --volume-id $VOL_ID \
  --description "Brewbase data volume lab backup" \
  --tag-specifications 'ResourceType=snapshot,Tags=[{Key=Name,Value=brewbase-data-snap},{Key=Project,Value=brewbase}]' \
  --query 'SnapshotId' --output text \
  --profile brewbase-lab)
echo "Snapshot: $SNAP_ID"

# Wait for completion (may take 1-5 minutes for a 20 GB volume)
aws ec2 wait snapshot-completed --snapshot-ids $SNAP_ID --profile brewbase-lab
echo "Snapshot complete"

# Verify the snapshot details
aws ec2 describe-snapshots --snapshot-ids $SNAP_ID \
  --query 'Snapshots[0].{Id:SnapshotId,State:State,Size:VolumeSize,Encrypted:Encrypted}' \
  --profile brewbase-lab
```

## Step 5: Restore snapshot to a new volume in a different AZ

```bash
NEW_VOL=$(aws ec2 create-volume \
  --availability-zone ap-south-1b \
  --snapshot-id $SNAP_ID \
  --volume-type gp3 \
  --encrypted \
  --tag-specifications 'ResourceType=volume,Tags=[{Key=Name,Value=brewbase-data-restored},{Key=Project,Value=brewbase}]' \
  --query 'VolumeId' --output text \
  --profile brewbase-lab)
echo "Restored volume: $NEW_VOL"

aws ec2 wait volume-available --volume-ids $NEW_VOL --profile brewbase-lab
echo "Restored volume ready in ap-south-1b"
# This volume would contain /data/test.txt if mounted on a new instance in ap-south-1b
```

## Cleanup

```bash
# Detach and delete volumes, then delete snapshot
aws ec2 detach-volume --volume-id $VOL_ID --profile brewbase-lab
aws ec2 wait volume-available --volume-ids $VOL_ID --profile brewbase-lab

aws ec2 delete-volume --volume-id $VOL_ID --profile brewbase-lab
aws ec2 delete-volume --volume-id $NEW_VOL --profile brewbase-lab
aws ec2 delete-snapshot --snapshot-id $SNAP_ID --profile brewbase-lab
echo "Cleanup complete"
```
