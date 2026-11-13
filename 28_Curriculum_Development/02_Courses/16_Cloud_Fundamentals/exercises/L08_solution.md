# C16-L08 Virtual networks, subnets and routing from first principles: reference solution

The CIDR plan was checked with the lab's `cidrcheck.py` and the route matches with a short Python script on the author's machine (Windows Git Bash, CPython 3.13) on 2026-11-13. The namespace parts of the lab were not run (see the lesson).

## Part 1 and 2: the plan

`prod-dr` uses `10.50.0.0/16`. It overlaps none of `10.10.0.0/16`, `10.20.0.0/16`, `10.30.0.0/16`, the acquired company's `10.40.0.0/16`, the pretend office `10.0.0.0/16` or `192.168.0.0/16`. Rows added to the sample CSV (zone offsets copied from prod, only the second octet changed):

```text
prod-dr,-,vpc,10.50.0.0/16
prod-dr,a,public,10.50.0.0/24      prod-dr,b,public,10.50.1.0/24      prod-dr,c,public,10.50.2.0/24
prod-dr,a,app,10.50.16.0/22        prod-dr,b,app,10.50.20.0/22        prod-dr,c,app,10.50.24.0/22
prod-dr,a,data,10.50.32.0/24       prod-dr,b,data,10.50.33.0/24       prod-dr,c,data,10.50.34.0/24
```

(One row per line in the real CSV.) Command and output *recorded*:

```text
$ python3 cidrcheck.py plan4.csv --onprem 192.168.0.0/16 10.0.0.0/16 10.40.0.0/16
PASS plan is valid: 4 environments, 36 subnets, no overlaps, growth space kept
```

## Part 3: route tables for `prod-dr`

| Tier | Destination | Target |
|---|---|---|
| Public | `10.50.0.0/16` | local |
| Public | `0.0.0.0/0` | internet gateway |
| App | `10.50.0.0/16` | local |
| App | `0.0.0.0/0` | NAT gateway |
| Data | `10.50.0.0/16` | local |

Matches for the app table, *recorded*:

```text
10.50.16.10  -> 10.50.0.0/16 local
203.0.113.50 -> 0.0.0.0/0 nat
192.168.4.4  -> 0.0.0.0/0 nat
```

- `10.50.16.10`: matches `/16` and `/0`; the longer prefix (/16) wins, so it stays inside the network.
- `203.0.113.50`: only `/0` matches, so it goes to the NAT gateway and out to the internet.
- `192.168.4.4`: this is the office, but only `/0` matches, so the packet goes **to NAT and onto the public internet, where it is lost**. To reach the office privately, a more specific row `192.168.0.0/16` to the VPN or peering attachment must be added (L10). This is the typical result of "I connected the networks and nothing works": the route is missing.

## Part 4: the package download

The app instance sends a packet to the mirror's address. Its subnet's route table has no more specific match than `0.0.0.0/0`, whose target is the NAT gateway. The NAT gateway sits in a public subnet; it rewrites the source to its public address and port and stores the mapping, then the public route table sends the packet to the internet gateway, which forwards it to the mirror. The mirror replies to the NAT gateway's public address; the gateway finds the mapping, rewrites the destination to the instance's private address and the reply is delivered locally. Any packet from outside with no mapping is dropped.

## Marking

| Criterion | Evidence |
|---|---|
| Checker passes with the extra ranges | Part 2 output |
| No overlap with any listed range | `10.50.0.0/16` argument above |
| Route tables as required | Part 3 table |
| Longest-prefix answers with reasons naming prefix lengths | Part 3 bullets |
| Explanation names instance, route table, NAT gateway, internet gateway and reply | Part 4 |

Common weak answers: reusing `10.30.0.0/16` offsets with the old second octet; adding a default route to the data table; forgetting that the office range needs its own route.
