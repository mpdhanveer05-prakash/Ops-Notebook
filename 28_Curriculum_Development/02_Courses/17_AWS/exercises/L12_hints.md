# C17-L12 — EBS: volumes, snapshots and encryption: Knowledge Check Hints

**Q1 hint:** gp3 and gp2 both max at 3000 IOPS baseline, but which one makes you provision more GB to get there? Which one gives 3000 IOPS on a 1 GB volume?

**Q2 hint:** EBS volumes are pinned to their AZ at creation. The only way to cross AZ boundaries is through an intermediate step that is not a volume. What is that intermediate artifact?

**Q3 hint:** "Incremental" means only the difference is stored after the first. What does the first snapshot store? If 100 GB is provisioned but only 40 GB has data, how large is the first snapshot?

**Q4 hint:** "EBS Encryption by Default" applies when no key is specified. What is the name of the key AWS automatically uses for EBS encryption? Is it a customer-managed or AWS-managed key?

**Q5 hint:** EBS encryption happens at the hardware layer of the host server. Where does the actual CPU overhead of encryption go? Does AWS charge for the extra compute?

**Q6 hint:** Snapshots only save blocks that contain data, not empty blocks. After the first snapshot, only changed blocks are saved. How does this affect the size of snapshot 2 if only 5 GB changed?

**Q7 hint:** DLM enforces an exact retain count. When the count is 7 and a new snapshot arrives, the total would be 8. What does DLM do immediately after creating the 8th?

**Q8 hint:** Think about what happens at boot when Linux tries to mount a volume listed in `/etc/fstab` that is not present. Does Linux wait forever, or does it continue? What option changes this behavior?
