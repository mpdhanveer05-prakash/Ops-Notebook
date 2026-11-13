# C16-L21 Designing for high availability: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the single-points-of-failure table</summary>

Walk one order from the customer to the database and back. For every component write a row: "component, what happens if only this disappears, what removes the weakness". Include DNS, the load balancer, the application, the database, the outbound path (NAT) and one row about people or process (for example "only one person knows the failover steps"). Six rows is the minimum, not the target.
</details>

<details>
<summary>Hint 2: how many instances per zone?</summary>

First find how many instances carry the peak: peak load divided by the capacity of one instance, rounded up. Then ask: after one zone is lost, how many zones are left? Those remaining zones, together, must hold at least that many instances. So the number per zone is that number divided by the number of *remaining* zones, rounded up. Check by removing a zone in your head and counting capacity.
</details>

<details>
<summary>Hint 3: availability from a zone figure</summary>

The application tier works while enough zones are up to carry the peak. For two zones with every zone sized to carry the peak, one surviving zone is enough: the tier fails only if both zones fail. For three zones with two instances each, any two zones are enough: the tier fails if two or three zones are down. Write the probability of exactly `k` zones being up as the number of ways to choose them times `z^k` times `(1 - z)^(n - k)` and add the cases that work. Python's `math.comb` gives the number of ways.
</details>

<details>
<summary>Hint 4: do not forget the other costs</summary>

Every extra zone adds a NAT gateway (given as 0.045 per hour). Multiply by 730 hours. A third zone also means one more subnet set, one more place to deploy and test, and more cross-zone traffic; these do not appear in the arithmetic but belong in the recommendation.
</details>

<details>
<summary>Hint 5: choosing and defending</summary>

Compare the monthly cost difference with the downtime difference in seconds. Ask which of the two assumptions is more dangerous: that zones fail independently, or that failover is instant. Name one and say how you would test it. A recommendation without a trade-off is incomplete.
</details>

<details>
<summary>Hint 6: self-review checklist</summary>

Does the script run and print every number in the document? Are the instance counts the smallest integers that work? Does the SPOF table say what removes each weakness? Is there an assumption stated? Is every provider-specific claim marked "check the current documentation"?
</details>
