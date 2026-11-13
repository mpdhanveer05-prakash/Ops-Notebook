# Brewbase single-VM design (the system under review)

> This is the design built in C16-LAB12, written out as a review input so the lab runs standalone. If your own LAB12 build differs, note the differences in your review. Facts below are invented for the review exercise; they describe a plausible beginner build, not a recommendation.

## Overview

Brewbase production runs on **one virtual machine in one availability zone** of one region. It was built by hand over SSH by one engineer six weeks ago. About 150,000 orders a month, with a morning and lunchtime peak and a weekend peak. The owner has asked for a review before the shops are told "this is the real system".

## Components and layout

| Item | Detail |
|---|---|
| VM | 2 vCPU, 8 GB memory, Ubuntu LTS, 60 GB SSD disk, always on |
| Address | One public IPv4 address, A record `brewbase.example` at a DNS provider |
| Runtime | Docker Compose with `web` (NGINX + static React build), `orders-api`, `inventory-api`, `worker`, `postgres`, `cache` (Valkey), `queue` (RabbitMQ) |
| Published ports | NGINX 80 and 443; **also** 5432 (postgres), 5672/15672 (RabbitMQ) and 3000 (orders-api) are published on the host (`0.0.0.0`) for debugging |
| Cloud firewall | Inbound allowed: 22 (SSH) from anywhere, 80 and 443 from anywhere. Outbound: all |
| Access | One shared SSH key pair used by three engineers; the private key is in a shared chat folder; root login disabled; no MFA anywhere on the cloud account except the owner's login |
| Secrets | Database password, RabbitMQ password and an API signing key live in a plaintext `.env` file in the project directory on the VM disk; the same file is committed in an old git commit (history not cleaned) |
| TLS | Certificate issued manually with a free certificate authority tool 70 days ago; renewal is a calendar reminder |
| Deployment | An engineer logs in over SSH, runs `git pull` and `docker compose up -d --build` on the VM; no staging; no rollback other than "check out the previous commit" |
| Backups | A nightly `pg_dump` cron job writes a compressed file to `/var/backups` on the **same disk**; files older than 30 days are deleted by the same script; a disk snapshot was taken once, manually, at build time |
| Restore | Never tried |
| Patching | Operating system updates are applied manually when someone remembers; automatic security updates are off |
| Monitoring | None. Engineers read `docker compose logs` when a shop calls. No alerts. Container logs are kept on the VM disk with default Docker settings (no rotation configured) |
| Sizing | Chosen by guess; no load test was ever run. Peak CPU was seen at about 70 percent during one lunchtime |
| Cost control | No budget, no tags, no owner for the cloud bill; monthly cost about the same as one new coffee machine lease |
| Infrastructure as code | None; the VM, firewall and DNS were created in the provider console |
| Environments | Production only. The developers test on laptops |
| Location | Region chosen because it was the default in the console; nearest to the owner's office |

## Business expectations given to the reviewer

- Orders must not be lost; a lost order is a lost sale and an angry barista.
- The shops open at 06:30 local time; an outage before opening is worse than one at 15:00.
- The owner would accept up to about two hours of downtime in a bad month, and losing at most about a day of data, but has not written this down.
- The owner can spend a little more for safety but not double the bill.
