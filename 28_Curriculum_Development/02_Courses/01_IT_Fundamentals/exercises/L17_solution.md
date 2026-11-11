# C01-L17 Practical assignment: reference solution

Open only after you have a complete brief of your own. Parts 1, 3 and 5 have many good answers; parts 2 and 4 have one correct result.

## 1. Shop kit list (one new shop)

| Component | What it is for | Owning role |
|---|---|---|
| Two till tablets | Take orders at the counter through the ordering app | Help desk / end-user computing (devices), with the application team for the till software |
| Barista queue screen | Shows incoming orders to staff | End-user computing |
| Wi-Fi access point(s), staff and guest networks kept separate | Connects tills, screen and staff devices; guest Wi-Fi for customers without access to staff systems | Network engineer |
| Small switch | Connects the wired devices (access point, router, any wired till) in the shop LAN | Network engineer |
| Router/firewall | Connects the shop LAN to the internet provider and blocks unwanted traffic (nothing from the internet may reach the tills) | Network engineer (firewall rules reviewed with the security engineer) |
| Internet connection (business line) | Carries orders to the cloud ordering app; optionally a mobile-data backup line to remove a single point of failure | Network engineer (manages the provider contract and line) |
| VPN tunnel to the colocation rack | Lets staff reach internal systems (file shares, monitoring) as if on the private network | Network engineer |
| Device management enrolment for tills and the manager's laptop | Pushes settings and updates, enforces screen locks and encryption, allows remote wipe | End-user computing, with the security engineer for policy |
| Monitoring of the shop router and line | Alerts on-call if the shop drops off the network before staff notice | Network engineer / SRE (monitoring) |

Six or more items with correct roles pass. The first six rows above (or equivalents) are the minimum required by the acceptance criteria.

## 2. Rack check

```text
Space:  9U used + 2U new host = 11U of 21U          → fits (10U left)

Power limit under the 80% rule: 0.8 × 2,000 W = 1,600 W
Load with new host:   1,180 W + 450 W = 1,630 W  = 81.5% of 2,000 W
1,630 W > 1,600 W                                    → does NOT fit, over the rule by 30 W
```

(Heat would rise to 1,630 × 3.412 ≈ 5,562 BTU/h; not required, but a good extra.)

**Conclusion:** the host fits by space but breaks Brewbase's 80% power rule by 30 W, a typical example of a small rack running out of power before space.

**Options (any two well-explained ones pass):**
- **Ask the colocation provider for a larger power allocation** (for example 3,000 W), accepting a higher monthly fee.
- **Run the loyalty service as VMs on the two existing hosts** instead of adding a third, if they have spare CPU and memory. The check: if one host fails, the other must be able to run *all* VMs, including the new ones.
- **Replace older or less efficient equipment** with lower-power models to free up headroom.
- **Run the loyalty service in the public cloud** (see part 3), which removes the rack question entirely.

Answers that say "it fits" because 1,630 W is under 2,000 W ignored the 80% rule and fail this part.

## 3. Hosting recommendation (example)

**Recommendation: run the loyalty service in the public cloud, next to the ordering application.**

- **Reason 1, the workload's shape:** loyalty points are earned when customers order, so the load follows the ordering app's morning rush and quiet afternoons. Cloud capacity can grow and shrink with that pattern; a colo host must be sized for the peak all day.
- **Reason 2, where its data and partner live:** the service talks constantly to the ordering app and its PostgreSQL database, which already run in the cloud. Keeping them together avoids sending every order across the VPN to the rack, which would add latency and make the shops' orders depend on the rack as well as the cloud.
- **Reason 3, the rack constraint:** it avoids the power problem found in part 2 without paying for a bigger allocation or a new server.
- **Downside / risk:** ongoing monthly cost that grows with usage and must be watched (C27 covers cloud cost), and loyalty data contains personal information about customers, so the cloud account's security settings and data-location rules must be checked before launch.

A colocation recommendation can also pass, for example: "the existing hosts have spare capacity, the load is small and steady, and the IT team already runs the rack", with a downside such as "orders now depend on the VPN to the rack" or "a power upgrade is needed". What fails is a reason with no link to the workload or the model ("cloud is modern").

## 4. ITSM records

| Situation | Record type | Why |
|---|---|---|
| (a) Laptops and accounts for the four new shop managers | **Service request** | Standard, pre-approved joiner request; nothing is broken |
| (b) Installing the third host | **Change** | Adds infrastructure that could affect services; needs a plan, approval and a way back (normal change) |
| (c) Opening day, Shop 7's tills cannot reach the ordering app | **Incident** | Service broken now for users; restore it first |
| (d) The same failure appears at all four new shops, cause unknown | **Problem** | An unknown underlying cause behind several incidents; each shop's outage is still logged and handled as an incident, and the problem record links them |

All four must be correct. For (d), "incident" alone is not accepted: the point is that a repeated failure with an unknown cause needs a problem record.

## 5. Identity paragraph (example)

> On her first day, the new Shop 8 manager is a **joiner**: IT creates one account for her in **Active Directory** and adds it to the "Shop managers" group, and the account is synchronised to **Microsoft Entra ID**. Through **single sign-on** she signs in once, with multi-factor authentication, and reaches email, the ticketing tool and the till admin page without separate passwords. When she leaves, the **leaver** step disables her AD account and removes her group memberships; the change syncs to Entra ID, so her access to every SSO-connected application is removed at once. Any tool that was not connected to SSO would have to be removed by hand, which is why everything should use the central identity provider.

## Marking notes

- **Part 1:** each item needs a purpose and a role. "Network engineer" for every item is wrong for tills and the barista screen.
- **Part 2:** working must show units and watts. The conclusion must be "fits by space, fails the 80% power rule".
- **Part 3:** two reasons and one downside, each tied to a property of the workload (variable load, dependency on the ordering app, personal data) or of the model (rack power limit, monthly cost, existing skills).
- **Part 4:** service request, change, incident, problem, in that order.
- **Part 5:** all five terms used correctly; Entra ID must not be described as "AD in the cloud"; the leaver step must remove access, not only stop new access.
