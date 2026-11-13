# C16-L22 Disaster recovery, RTO and RPO: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the stored volume in part 1</summary>

If a 50 GB base backup is taken every day and each is kept 30 days, 30 base backups are stored at any time. The log is 5 GB a day for 30 days. Add the two volumes; multiply by the price per GB-month. For the cross-region copy, the same volume is stored again at the second price, and everything you copy has to be transferred once: what is the volume copied in a month, if you copy 50 GB of base backup and 5 GB of log every day?
</details>

<details>
<summary>Hint 2: a table for the cost</summary>

Make a small table with a row per cost line (primary storage, recovery storage, transfer): quantity, unit, price, monthly cost. Add a total row. Divide the cross-region total by the same-region total for the ratio.
</details>

<details>
<summary>Hint 3: the tabletop</summary>

For each copy ask three questions: Where does it live (account, region)? Which credentials can delete or encrypt it? Is anything preventing deletion even for an administrator? A copy that production's own credentials can delete is not a survivor, however many copies you have.
</details>

<details>
<summary>Hint 4: choosing schedules to test</summary>

The lab's disaster is at t = 12,599.75 seconds, a quarter of a second before the time 12,600, which is a multiple of 60, 120, 300, 600, 900 and 1,800. If you choose a shipping interval from that list, the measured RPO is the interval minus 0.25 s. Use two different shipping intervals and two different base-backup intervals, so that you can show the effect of each setting separately: keep one fixed while you change the other.
</details>

<details>
<summary>Hint 5: defending the schedule</summary>

Say what sets the RPO (shipping) and show that it meets the 5-minute target (300 s). Say what the base-backup interval does (replay time and storage, not RPO). Say what you pay: more frequent shipping means more objects and requests; more frequent base backups mean more storage; less frequent ones mean longer replay. Give one number from your own runs.
</details>

<details>
<summary>Hint 6: assumptions</summary>

Candidate assumptions: the backup copies are created without error; the restore speed is 100 MB/s; the log and base backups are not corrupted; the attacker cannot change the object lock policy; the recovery region has capacity; the model's virtual time represents real change rates.
</details>
