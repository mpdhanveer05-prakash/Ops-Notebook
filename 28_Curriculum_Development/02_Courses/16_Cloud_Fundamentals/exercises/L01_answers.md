# C16-L01 From a back-office server to the cloud: knowledge check answers

1. **c) Guaranteed lowest price.** The five characteristics are on-demand self-service, broad network access, resource pooling, rapid elasticity and measured service. Nothing in the definition promises a price.

2. **Pooling enables elasticity.** The provider serves many customers from one shared pool of hardware. Different customers peak at different times, so the capacity one customer releases at 09:45 can be handed to another. Without pooling, each customer would need spare hardware sitting idle for its own peak, and "rapid elasticity" would mean the provider owned a lot of unused machines for each customer, which would be uneconomic.

3. **Cost comparison.**
   - Owned: 10 units x INR 20,000 = INR 2,00,000 per year.
   - Metered: normal 2 x 168 x 48 = 16,128 unit-hours; peak 10 x 168 x 4 = 6,720 unit-hours; total 22,848 unit-hours x INR 3 = INR 68,544.
   - Metered is cheaper (about 34 percent of owning).
   - Utilisation of owned hardware: 22,848 / (10 x 8,760 = 87,600) = 0.261, about 26 percent.
   (52 weeks of 168 hours is 8,736 hours, a day short of 8,760; the exercise tells you to use these figures and the difference is immaterial.)

4. **Not cloud.** Provisioning needs an e-mailed order and a person, so it fails **on-demand self-service**. If the provider cannot add or remove capacity quickly it also fails **rapid elasticity**; and if the bill is a fixed monthly rent per server rather than usage, it fails **measured service**. (Resource pooling is also absent if the server is dedicated.) It may still be a good service; it just is not cloud by this definition.

5. **Why "no backups needed" is wrong.** Any two of: (a) replication copies mistakes and deletions to the replica, so an accidental `DELETE`, a bad deploy or ransomware is replicated too; (b) the provider's responsibility is the platform, not your data content, under the shared-responsibility model; (c) a backup is only proven by a tested restore, which the provider does not perform for you; (d) a backup must be in a separate failure and access domain so that a compromised account cannot erase both.

6. **b)** The console, CLI and SDKs are all clients of one control-plane API, so anything one can do the others can. Scripts do not bypass permissions (d is false): they use the same identities and policies.

7. **Goals not met by a lift-and-shift of one VM.** Any three of: "no more 07:42 outages" (one VM does not scale out); "survive the loss of the building" (it can, if the VM's region is a different place, but a single VM in a single zone still has one failure domain, so not met without more design); "a proven backup" (nothing changes unless backups are built and a restore tested); "not one person" (nothing documented as code yet); "predictable cost" (an always-on VM sized for the peak may be dearer than the old server); and "data stays in India" is met only if a region in India is chosen (L03). A good answer names three and gives the reason.

8. **Safe delete.**
   ```python
   def delete(sid):
       s = servers.pop(sid, None)
       if s is None:
           return {"error": "not found"}
       return {"id": sid, "seconds_billed": round(time.time() - s["start"], 2)}
   ```
   `dict.pop(key, default)` returns the default instead of raising `KeyError`. Real APIs also return a "not found" error for unknown ids, and good clients treat deleting something already gone as success (idempotent delete).
