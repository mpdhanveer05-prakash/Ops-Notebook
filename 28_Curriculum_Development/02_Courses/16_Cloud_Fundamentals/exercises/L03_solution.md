# C16-L03 Deployment models, regions and availability zones: reference solution

Verified on 2026-11-13 in Git Bash on Windows with internet access: `solution.sh` (which runs `setup.sh` and `measure.sh`) followed by `check.sh` passed; `cleanup.sh` removed the folder. Not run on Ubuntu 24.04. Service availability and prices were **not** looked up by the script and are recorded as `unverified`.

## What a good decision record contains

1. **Table.** At least six regions, two providers, the median connect time from five or more samples, date and city.
2. **Gates.** Residency: only the Indian regions in the list remain (for example Mumbai, Hyderabad, Delhi). Services: each remaining region checked against the provider availability pages for managed PostgreSQL, a container platform and object storage, with date and URL.
3. **Latency.** Medians among surviving regions. A good answer compares each number to the physical floor and says which numbers it distrusts. In the authoring run the Google-hosted endpoints measured almost the same (about 60 to 90 ms) for Mumbai, Singapore, Belgium and Iowa, which is impossible for real regional distances, so they reveal a front door. The AWS-hosted endpoints rose with distance (about 80 to 100 ms for Indian regions, about 285 ms for Ireland and N. Virginia from that machine). A learner on another network will see different numbers.
4. **Price.** One reference service per provider with units, date and source URL.
5. **Decision.** A primary and a backup region, both in India, in different cities of the same provider so that the services match. Example: primary Mumbai, backup Hyderabad (AWS) or Delhi (Google).
6. **Deployment model.** Public cloud with one provider; multi-cloud is rejected because the two-person team has no named requirement for a second provider.
7. **Risks and revisit triggers.** For example: a required service missing in the chosen region; time-of-day variation in measurements; a change in prices, regional launches or DPDP rules.

## Example decision.md (shortened)

```text
Primary region: ap-south-1 (Mumbai)
Backup region: ap-south-2 (Hyderabad)
Evidence: median connect from Pune 100 ms (Mumbai), 81 ms (Hyderabad), 284 ms (N. Virginia).
Gates: residency leaves Mumbai and Hyderabad; PostgreSQL, container platform and object storage
confirmed in both on <date> from <URL>. Price note: <value with units> on <date>.
Reasoning: both Indian regions pass the gates; the latency difference between them is within the noise
of the measurement, so the choice follows price and the backup rule.
Deployment model: public cloud, one provider; multi-cloud rejected (no named requirement).
```

(The latency figures in the example are from the authoring run and are not a recommendation; the learner's own measurements and facts replace them.)

## Marking notes

- 6 marks for the measurement table (6 regions, 2 providers, 5 samples, date and city).
- 6 marks for facts: complete notes, dated, with sources; `unverified` is accepted where honest but loses the mark.
- 4 marks for logic: gates before latency and price; backup region different and in India.
- 2 marks for critical reading of the numbers (floor check, front-door caveat).
- 2 marks for risks and revisit triggers.
- Pass: 16 of 20. Invented prices or availability claims without a source cap the facts section at 2 marks.
