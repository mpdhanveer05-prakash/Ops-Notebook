# C16-L04 Your first cloud account, safely: reference solution

Status: the offline scripts were run in Git Bash on Windows on 2026-11-13 (`solution.sh` then `check.sh` passed). The provider console and CLI steps were **not** run against a real account; the sample evidence is written from the documented flows and uses fake identifiers.

## Reference evidence file

`labs/LAB04_.../solution.sh` writes it. Its five sections:

1. **MFA.** Authenticator app plus a second method (security key); recovery codes kept offline; owner has no access keys and is used only for billing changes.
2. **Identity check.** AWS example: `Arn` = `arn:aws:sts::123456789012:assumed-role/learner/asha-learner` (not root).
3. **Budget.** `brewbase-learning-monthly`, 5.0 USD, MONTHLY, notifications at 50, 80 and 100 percent to a mailbox read daily; a note that alerts lag and do not stop spending.
4. **Tags and naming.** `owner=asha`, `environment=learning`, `cost-centre=brewbase-course`, `expiry=2026-12-01`; names like `bb-learn-web-01`.
5. **Free offer and cleanup.** End date in the calendar (verified on the provider page at sign-up); cleanup routine of list, delete in reverse dependency order, verify empty, check the bill the next day.

## Marking notes

- 4 marks: MFA correct (phishing-resistant method preferred, recovery arrangement, no keys on owner).
- 4 marks: identity check from a non-owner identity.
- 4 marks: budget of 5 per month with the three thresholds shown and the lag/no-cap limitation understood.
- 3 marks: four tags and a naming convention.
- 3 marks: free offer end date and consequence taken from the provider's current page, with the date checked, and a cleanup routine.
- 2 marks: no secrets and sensible redaction.
- Pass: 14 of 20. Automatic zero for the evidence if it contains a real credential (the learner must rotate it).
- Walkthrough-path learners: the same marks, but "identity" and "budget" marks are given for explanation of what the output means in their own words.
