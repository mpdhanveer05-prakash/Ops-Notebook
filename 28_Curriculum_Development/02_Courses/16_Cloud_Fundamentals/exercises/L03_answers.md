# C16-L03 Deployment models, regions and availability zones: knowledge check answers

1. **b)** An availability zone is an isolated location within a region with independent power, cooling and networking. (a) is not a technical unit; (c) describes an edge location; (d) is unrelated.

2. **Region, zone, edge.**
   - *Region*: a geographic area with its own control-plane endpoint and capacity. It protects (by being separate) against the failure of another region and decides the base latency for dynamic requests and the country where data sits.
   - *Availability zone*: isolated location(s) inside a region. It protects against a local power, cooling or network failure and keeps replication fast because zones are linked by low-latency networks.
   - *Edge location*: a small site near users for caching, DNS and network functions. It speeds up static content and DNS; it does not hold your databases and is not where your application runs.

3. **Minimum RTT.** 2 x 2,400 km / 200,000 km/s = 0.024 s = **24 ms**. Real RTT is higher because cables do not follow straight lines (they follow coasts, seabeds and rights of way), because signals pass through routers, switches and firewalls that each add delay, and because of queuing when links are busy.

4. **Plausibility.** Pune is far closer to Mumbai (about 120 km) than to Hyderabad (about 500 km), so a lower time to Hyderabad is suspicious even though 14 ms and 18 ms are physically possible. Check: take more samples and compare medians, repeat at another time, check whether either endpoint is a global front door that answers from a nearby edge, check for a corporate proxy, run `traceroute` to see the path, and check that both URLs are the same kind of endpoint. Do not conclude from one pair of numbers.

5. **Community cloud.** Several organisations with the same compliance concerns share infrastructure that they or a third party operate for the group. Public cloud serves any customer with a shared pool and offers no community-specific compliance boundary. (A well-designed public-cloud offering may still meet the rules; the question asks which model fits the description.)

6. **Three reasons against multi-cloud as a default for two people.** Any three of: twice the services, consoles, APIs and tools to learn; two identity and permission models to secure; two billing and cost-tracking systems; harder troubleshooting across boundaries; lowest-common-denominator design that wastes each provider's strengths; data transfer charges and latency between clouds; more places for configuration drift; and no named need that justifies the cost.

7. **Five other data locations.** Any five of: backups and snapshots; database replicas in another region; log storage and log shipping services; analytics or data-warehouse exports; monitoring and error-tracking tools; e-mail and SMS notification services; support tickets and attachments; CDN caches; developer laptops and test copies; third-party SaaS tools the data is sent to; message queues and dead-letter queues; cloud shell or build artefacts containing data.

8. **Example.**
   ```bash
   for i in 1 2 3 4 5; do curl -s -o /dev/null -m 10 -w "%{time_connect}\n" https://example.com/; done | sort -n
   ```
   ```text
   0.021
   0.022
   0.023
   0.025
   0.041
   ```
   Median = third value = 0.023 s = 23 ms; range 21 to 41 ms. Your values will differ; the answer must show five samples, the median and the range.
