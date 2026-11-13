---
id: C16-L12
course: C16
module: C16-M3
title: "First real deployment: Brewbase web on a cloud VM"
level: beginner
type: hands-on
estimated_minutes: 150
prerequisites: [C16-L04, C16-L05, C16-L09]
environment: cloud-free
cost: "USD 0 within free-tier or trial-credit limits if deleted the same day. If forgotten: roughly USD 3-10 per month for a small VM plus a public IPv4 address (verify current pricing). Budget alert from C16-LAB04 must exist first."
tools: ["One cloud account (AWS, Azure or Google Cloud) with the budget alert from C16-LAB04", "The provider CLI, logged in with a non-root identity", "curl, openssl, dig and an SSH key pair", "The cloud-init file from C16-LAB05"]
diagrams: [C16-D10]
labs: [C16-LAB12]
deprecations: [DEP-73, DEP-17]
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# First real deployment: Brewbase web on a cloud VM

## 1. Lesson introduction

Until now Brewbase has lived on your laptop and in local virtual machines. In this lesson it goes live on the public internet for the first time: one virtual machine, one firewall, one public IP address, a DNS name, and a padlock in the browser. Then, before the day ends, you delete all of it and prove that nothing is left to bill you.

That last part matters as much as the first. Most surprise cloud bills in the first year of learning come from one forgotten VM, one forgotten public IP address, or one forgotten disk. The habit of **creating with a tag and deleting with proof** is the real skill this lesson teaches. The web server is the easy part: you have already written the cloud-init file (C16-LAB05) that installs it. You reuse that file unchanged, which shows that a well-written bootstrap does not care whether the machine is a local VM or a cloud VM.

Three new ideas appear. First, the **network path to one VM**: a public address, a firewall that allows web traffic from everywhere and administration from one address only, and a name in DNS that points at the address. Second, **TLS with an ACME client**: a free, automatically issued and automatically renewed certificate, which is also how you learn why certificate lifetimes are getting shorter. Third, **cleanup with verification**: tags on everything, a delete order, and a listing command that must come back empty.

**The problem this lesson solves:** you can run Brewbase locally, but nobody else can reach it, and you do not yet know how to put a service on the internet safely, cheaply and reversibly.

## 2. Prerequisites

- C16-L04: you have a cloud account with multi-factor authentication, a budget alert and a working CLI under a non-root identity. **If the budget alert does not exist, stop and create it now.**
- C16-L05: you can write and read a cloud-init file with `packages`, `write_files` and `runcmd`.
- C16-L09: you know what a cloud firewall is and why SSH should not be open to the world.
- C04-L12 and C04-L15 (DNS and TLS basics): records, TTL, what a certificate proves.

**Self-check.** Try these before reading on.

1. Which DNS record type maps a name to an IPv4 address, and which to an IPv6 address? (Answer: `A` and `AAAA`.)
2. Who can read the user-data of a VM, and so what must never be in it? (Answer: anyone with view access to the VM configuration, and software on the VM through the metadata service; so no passwords, private keys or tokens.)
3. Why can a stopped VM still cost money? (Answer: its disk is still allocated, and several providers also charge for a public IPv4 address that is reserved or attached; only the compute charge stops.)

## 3. Learning objectives

After this lesson you will be able to:

1. Deploy a web server to a free-tier-eligible cloud VM using the cloud-init file from C16-LAB05.
2. Restrict administrative access to your own address or to identity-based sessions.
3. Publish the site under a DNS name with an automatically renewed TLS certificate.
4. Delete every resource created and prove with CLI output that nothing billable remains.

**How you will know:** `https://your-name/` shows the Brewbase page with a trusted certificate, port 22 answers only from your address (or is closed), `certbot renew --dry-run` succeeds, and the final listing command shows no resource tagged `lab=c16-lab12`.

## 4. Conceptual explanation

### 4.1 What "one VM on the internet" is made of

A single public web VM needs five things, and each one is a separate cloud object you can forget to delete:

| Object | What it is | Why it exists | Can it cost money after the VM is gone? |
|---|---|---|---|
| Virtual machine | CPU and memory, billed while running | Runs NGINX | Not once terminated |
| Boot disk (volume) | The VM's block storage | Holds the operating system and the site | Yes, if it is not deleted with the VM (check the "delete on termination" setting) |
| Public IP address | The address the internet uses | Lets browsers find the VM | Yes, if it is reserved separately (an Elastic or static IP) and not released |
| Firewall rules | Allow lists on ports and sources | Expose only what is needed | Rarely billed, but they remain as clutter and as a security risk |
| DNS records | Name to address mappings | Human-friendly name, needed for TLS | Possibly, if you pay for a hosted zone; also a dangling-record risk |

Tagging every object `lab=c16-lab12` is what makes the last row of the lesson, "prove nothing remains", a single query instead of a hunt.

### 4.2 Choosing a free-tier-eligible size and region

Free offers differ per provider and per account type, and they have changed recently (for AWS, newer accounts get a credit-based free plan for a limited period instead of the older twelve-month allowance; see DEP-17). The rule is simple: **do not trust this lesson, trust the console**. Before you create anything, find the page that says which instance types and regions are eligible for your account, write down the date you checked, and choose a size from that list. Typical candidates are the smallest general-purpose or burstable sizes (for example `t3.micro` or `t2.micro` on AWS, `Standard_B1s` on Azure, `e2-micro` on Google Cloud), but eligibility depends on region and account, so verify. On AWS a command such as `aws ec2 describe-instance-types --filters Name=free-tier-eligible,Values=true --query "InstanceTypes[].InstanceType"` lists eligible types for the current region; check the current CLI documentation for the exact flags.

A small VM has 1 GiB of memory or so. That is enough for NGINX serving a static site and far too little for a database, which is one reason the later lessons separate the tiers.

### 4.3 The network path for one VM

A request from a browser crosses these steps:

1. The browser asks DNS for the address of `brewbase.example.com` and gets the VM's public IPv4 address (and an IPv6 address if an `AAAA` record exists).
2. The packet reaches the cloud network. The **firewall** (security group, network security group or VPC firewall rule) checks it: allow TCP 80 and 443 from anywhere; allow TCP 22 only from the administrator's address.
3. The packet reaches the VM's network interface. In most clouds the VM itself only knows its **private** address; the provider's network translates between the public and private addresses one-to-one (this is not the NAT gateway of C16-L08; it is a static mapping that belongs to the public address).
4. The host firewall (if enabled, for example `ufw`) and then NGINX accept the connection.

Two consequences. A VM with a public address and a firewall that allows port 22 from `0.0.0.0/0` is attacked by automated scanners within minutes; this is normal, and it is why SSH is restricted. And if the website does not respond, the cause is one of the layers from C16-L11: name, route, cloud firewall, host firewall, listening process.

### 4.4 Administering the VM without exposing SSH

You have two options, in increasing order of safety:

- **SSH restricted to your own address**: add one inbound rule for TCP 22 with source `YOUR_IP/32`. Simple, free, and it breaks when your address changes (home connections often change address), so you must be able to edit the rule.
- **Identity-based sessions with no open port**: the provider's session tools open a shell through the provider's control plane, using your cloud identity and an agent on the VM, with no inbound port at all. Examples: AWS Systems Manager Session Manager, Azure's Bastion or serial and run-command options, Google Cloud's identity-aware tunnelling for SSH. They need an agent or a policy set up first, and the details change, so check the current documentation. This is the production-grade answer and a stretch goal here.

Never leave password login enabled and never reuse the lab's key for anything else.

### 4.5 DNS for the lab

You need a name, because TLS certificates are issued for names, not for bare IP addresses (by default; special-purpose certificates for IP addresses exist but are not what this lab uses). Options, from least to most effort:

- **A wildcard-DNS service** such as sslip.io, where a name like `203-0-113-10.sslip.io` resolves to the address embedded in it. It is a third-party service that is free, needs no registration and gets you a name in seconds. Certificate authorities apply rate limits per registered domain, and shared domains can hit them on busy days, so it can fail; verify it is still available.
- **A free subdomain** from a dynamic-DNS provider, if one is available to you.
- **Your own domain** at a registrar or a DNS host: an `A` record for `brewbase.yourdomain` pointing at the VM. Use a short TTL (for example 300 seconds) so that the record can change quickly, and delete the record at cleanup so that it does not point at an address some other customer will receive next (a "dangling record" is a known takeover risk).

The documentation addresses in this lesson (`203.0.113.0/24`) are reserved for examples and are not real servers.

## 5. Architecture and working principles

### 5.1 The deployment at a glance

Diagram C16-D10 shows every moving part of this lab: the name, the address, the firewall, the VM with NGINX and the certificate client, and the certificate authority that checks you control the name.

```mermaid
%% C16-D10 Single-VM Brewbase web deployment with DNS and TLS
%% Used in: C16-L12. Alt text: A browser resolves brewbase.example.com through public DNS to the VM public IP, connects through a cloud firewall that allows ports 80 and 443 from anywhere and port 22 only from the administrator address, and reaches NGINX on one VM. NGINX serves the static Brewbase build and holds a certificate issued by an ACME certificate authority, which validates domain control over port 80 and is renewed by a timer.
flowchart LR
    B["Browser"]
    DNS["Public DNS: A record brewbase.example.com to the VM public IP"]
    CA["ACME certificate authority"]
    ADM["Administrator (one IP address)"]
    subgraph CLOUD["Cloud account, one region, resources tagged lab=c16-lab12"]
        FW["Cloud firewall: 80 and 443 from anywhere, 22 from admin IP only"]
        subgraph VM["VM (Ubuntu 24.04, cloud-init from LAB05)"]
            NGINX["NGINX: serves /var/www/brewbase, redirects 80 to 443"]
            CERT["certbot and its renewal timer, certificate in /etc/letsencrypt"]
            DISK["Boot disk"]
        end
        IP["Public IPv4 address (billed while allocated)"]
    end
    B -->|"1 resolve name"| DNS
    DNS -->|"2 returns IP"| B
    B -->|"3 HTTPS"| IP
    IP --> FW --> NGINX
    ADM -->|"SSH"| FW
    CERT -->|"4 order certificate"| CA
    CA -->|"5 HTTP-01 challenge to port 80"| FW
    CERT --> NGINX
    NGINX --- DISK
```

*Figure 10. Single-VM Brewbase web deployment with DNS and TLS (C16-D10). The browser resolves the name, reaches the VM through a firewall that opens 80 and 443 to everyone and 22 to one address, and NGINX serves the site with a certificate that the ACME client obtained and renews.*

How to read it:

1. The browser resolves the name through public DNS and receives the VM's public IP address.
2. The browser connects over HTTPS to that address; the cloud firewall lets the packet through to NGINX.
3. The administrator reaches SSH only through the single rule for their own address.
4. The certificate client (`certbot`) orders a certificate for the name from an ACME certificate authority.
5. The certificate authority proves you control the name by making an HTTP request to port 80 of that name, which is why port 80 must be reachable from the internet even though you will redirect users to HTTPS.

**Alt text:** A browser resolves brewbase.example.com through public DNS to the VM public IP, connects through a cloud firewall that allows ports 80 and 443 from anywhere and port 22 only from the administrator address, and reaches NGINX on one VM. NGINX serves the static Brewbase build and holds a certificate issued by an ACME certificate authority, which validates domain control over port 80 and is renewed by a timer.

### 5.2 How ACME issues a certificate

ACME (Automatic Certificate Management Environment) is the protocol that lets software obtain certificates without a human. The sequence for the common HTTP-01 challenge:

1. `certbot` generates a key pair on the VM. **The private key never leaves the VM.**
2. It tells the certificate authority (CA) which name you want a certificate for.
3. The CA answers with a random token and says "make this token available at `http://NAME/.well-known/acme-challenge/TOKEN`".
4. The `certbot` NGINX plugin places the response where NGINX will serve it.
5. The CA fetches that URL from the public internet, possibly from several places. If it receives the right content, it has shown that whoever asked controls the web server at that name.
6. The CA signs a certificate and `certbot` installs it, edits the NGINX configuration to use it and, with `--redirect`, to redirect HTTP to HTTPS.

Failure modes you can now predict: if the firewall blocks port 80 from the internet, step 5 times out; if the name points to a different address than the VM, the CA reaches somebody else's server; if `server_name` in NGINX does not match the name, the plugin cannot find the server block.

### 5.3 Why renewal must be automatic, and why lifetimes are shrinking

Certificates expire so that a stolen key stops being useful and so that revocation (which works poorly in practice) matters less. Public certificates issued by the free ACME CA used in this lab have, at the time of writing, a 90-day lifetime, and the industry has announced a schedule to shorten the maximum lifetime of public certificates over the next few years; shorter-lived options already exist. The course's deprecation notes record the CA's plan for 45-day certificates by 2028, and the exact dates and numbers can change, so check the CA's and the browser forum's current announcements. The lesson for operators is stable: **renewal must run unattended and you must monitor it**, because a human remembering every few weeks does not scale. Two related changes affect older tutorials: the CA no longer sends expiry warning emails (DEP-73), and you should not hard-code renewal intervals (such as "renew every 60 days") but let the client decide, or use clients that follow the CA's renewal-information signal.

On Ubuntu, the `certbot` package installs a systemd timer that runs the renewal check regularly (commonly twice a day) and renews only certificates that are close to expiry. `certbot renew --dry-run` rehearses a renewal against the CA's staging environment without changing the live certificate; it is your test that automation works.

### 5.4 Public IPv4 addresses cost money, and a stopped VM is not free

IPv4 addresses are scarce, and several providers now charge for every public IPv4 address, including the address attached to a VM (AWS began charging per address-hour for all public IPv4 addresses in 2024; other providers have comparable or different rules, so check each pricing page). The charge for a single address is small per hour and noticeable per month: at USD 0.005 per hour, 730 hours is 0.005 x 730 = USD 3.65. Add the VM's compute and the disk, and "roughly USD 3-10 per month" for the forgotten lab is the right order of magnitude. When a VM is **stopped**, compute billing stops but the disk remains, and an address that stays allocated may keep billing; when it is **terminated** (deleted), most of these stop, but only if the disk and any separately reserved address were also deleted. This is why the cleanup step verifies instead of trusting.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about any named company.

**The weekend experiment.** A developer launches a VM on Friday afternoon to test a web app, closes the laptop, and stops the VM on Saturday "to save money". The disk and a reserved public address keep billing. Three months later the monthly statement shows a charge nobody can explain. A `lab` tag and a Friday-evening cleanup query would have found it.

**The expired certificate.** A small team installed a certificate by hand and set a calendar reminder. The person who owned the reminder changed teams, and the site went down with a browser warning on the day the certificate expired. Automated renewal plus an external check that alerts when the certificate has fewer than, say, 14 days left would have prevented it.

**The port that scanners found.** A test VM was launched with SSH open to the world and password login enabled. Within hours the authentication log showed thousands of failed attempts from many addresses, which is ordinary background noise on the internet. Restricting the source to one address and disabling password login removed the exposure; identity-based sessions removed the port altogether.

**The same file everywhere.** A team used one cloud-init file for the developer's local VM, the staging VM and the production VM. When a package name changed, the local test caught it before the cloud did. This is the reason LAB12 reuses the LAB05 file unchanged.

## 7. Technical demonstration

All commands below run on your own machine (Bash) or on the VM (Ubuntu 24.04). Values like `203.0.113.10` and `brewbase.example.com` are placeholders; replace them. Provider commands are shown for AWS as the worked example; the lab README has the Azure and Google Cloud versions. **Provider CLIs change, so check `aws ec2 help` or the current documentation if a flag is rejected.** None of the commands in this section were run by the course authors (no cloud account was available while writing); the lab is a manual lab for that reason.

### 7.1 Create the firewall and the VM with tags

```bash
export AWS_DEFAULT_REGION=REGION
AMI=$(aws ssm get-parameter --name /aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id --query Parameter.Value --output text)
SG=$(aws ec2 create-security-group --group-name c16-lab12 --description "C16 LAB12" \
  --tag-specifications 'ResourceType=security-group,Tags=[{Key=lab,Value=c16-lab12}]' --query GroupId --output text)
aws ec2 authorize-security-group-ingress --group-id $SG --protocol tcp --port 80  --cidr 0.0.0.0/0
aws ec2 authorize-security-group-ingress --group-id $SG --protocol tcp --port 443 --cidr 0.0.0.0/0
aws ec2 authorize-security-group-ingress --group-id $SG --protocol tcp --port 22  --cidr MYIP/32
aws ec2 run-instances --image-id $AMI --instance-type t3.micro --key-name MYKEY --security-group-ids $SG \
  --user-data file://files/brewbase-web.cloud-init.yaml --metadata-options HttpTokens=required \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=lab,Value=c16-lab12}]' 'ResourceType=volume,Tags=[{Key=lab,Value=c16-lab12}]'
```

What each part does: the first line finds the current Ubuntu 24.04 image through a public parameter that the image publisher maintains (the exact parameter path is the publisher's convention; verify in current documentation); `--tag-specifications` puts the `lab` tag on each object **at creation**, including the disk, so cleanup can find them; `--user-data` hands over your LAB05 file unchanged; `--metadata-options HttpTokens=required` makes the instance metadata service accept only session-token requests, as discussed in C16-L05. The first `authorize` lines open 80 and 443 to the world and 22 to your `/32` only. Expect the command to print an instance description; the VM needs one to three minutes to boot and run cloud-init.

### 7.2 Test by address, then publish the name

```bash
curl -s http://203.0.113.10/ | head -3
dig +short brewbase.example.com
```

```text
<!doctype html>
<html><head><title>Brewbase</title></head>
203.0.113.10
```

If `curl` by address hangs, use the C16-L11 checklist (firewall, then host firewall, then listener). If `dig` shows nothing, the record is missing or has not propagated; wait for the TTL and check for typos. Only continue to TLS when name-based HTTP works.

### 7.3 Get the certificate and redirect

On the VM (connect through your restricted SSH rule or your session tool):

```bash
sudo sed -i 's/server_name _;/server_name brewbase.example.com;/' /etc/nginx/conf.d/brewbase.conf
sudo nginx -t && sudo systemctl reload nginx
sudo certbot --nginx -d brewbase.example.com --agree-tos --register-unsafely-without-email --redirect --non-interactive
sudo certbot renew --dry-run
systemctl list-timers | grep -i certbot
```

Flags: `--nginx` uses the NGINX plugin (edits the config and reloads), `-d` is the name, `--redirect` makes plain HTTP redirect to HTTPS, `--non-interactive` suppresses prompts, and `--register-unsafely-without-email` skips the contact address (acceptable for a lab; in production use a monitored address). Expected output ends with a message that a certificate was received and deployed, then a dry run that reports that all simulated renewals succeeded, and a timer line. Wording varies by version.

### 7.4 Verify from outside

```bash
curl -sI http://brewbase.example.com/ | head -2
curl -sI https://brewbase.example.com/ | head -1
echo | openssl s_client -connect brewbase.example.com:443 -servername brewbase.example.com 2>/dev/null | openssl x509 -noout -issuer -enddate
```

```text
HTTP/1.1 301 Moved Permanently
Location: https://brewbase.example.com/
HTTP/2 200
issuer=C = US, O = (the CA's organisation), CN = (the CA's intermediate name)
notAfter=Feb 11 09:00:00 2027 GMT
```

(The issuer and date will differ; the `notAfter` line shows when the certificate expires, which for the 90-day certificates used at the time of writing is about three months after issue.) Open the site in a browser and inspect the padlock. From a different network, such as a phone hotspot, run `nc -zv -w 3 brewbase.example.com 22`: it must time out, because your home address is the only one allowed.

### 7.5 Delete everything and prove it

```bash
aws ec2 terminate-instances --instance-ids INSTANCE_ID
aws ec2 wait instance-terminated --instance-ids INSTANCE_ID
aws ec2 delete-security-group --group-id $SG
aws ec2 describe-volumes   --filters Name=tag:lab,Values=c16-lab12 --query 'Volumes[].VolumeId' --output text
aws ec2 describe-addresses --query 'Addresses[].PublicIp' --output text
aws ec2 describe-instances --filters Name=tag:lab,Values=c16-lab12 --query 'Reservations[].Instances[].State.Name' --output text
```

Order matters: the firewall cannot be deleted while the VM still uses it, so terminate first and wait. The three listings must show nothing, except that a terminated instance can remain listed with the state `terminated` for a while, which is not billable. Delete the DNS records you created. Finally, check the provider's cost page the next day: no running resources for the lab should appear. A single provider-wide tag query, where one exists (for example a resource-tagging API), is a useful second check, but such queries can lag behind deletions and may not cover every resource type, so use the per-service listings as the primary proof.

## 8. Hands-on lab

**Lab C16-LAB12: Deploy, secure and delete Brewbase web on a real cloud VM** (about 150 minutes, `manual` automation because it needs a real cloud account; the lab has a cost warning, a cost estimate and a cleanup proof). You will:

1. Confirm the budget alert from C16-LAB04 and the free-tier eligibility of your chosen size and region.
2. Create a firewall and one VM tagged `lab=c16-lab12` from the LAB05 cloud-init file (AWS, Azure and Google Cloud commands are in the README).
3. Test by IP address, publish a DNS name, and obtain a certificate with `certbot`.
4. Run `files/check_site.sh NAME` from your machine and prove the SSH restriction from another network.
5. Delete every resource and keep the empty listings as your evidence.

Full instructions, expected output, the cost warning and cleanup are in `labs/LAB12_Deploy_Secure_And_Delete_Brewbase_Web_On_A_Real_Cloud_VM/README.md`. If you cannot or do not want to open a cloud account, read the README and write the evidence file as a documented walkthrough, marking it clearly as a walkthrough. No later required lab depends on a real account.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Starting without a budget alert | The alert is the safety net for every other mistake | Stop; create the budget from C16-LAB04 first |
| Choosing a size without checking eligibility | Free-tier lists differ by account, region and date | Read the console's eligibility page and write down the date |
| `curl` by IP hangs | Firewall rule missing or wrong source; VM still booting | Wait two minutes; list the rules; use the C16-L11 checklist |
| Name works over HTTP but certbot fails with a timeout | Port 80 not reachable from the internet, or the name points at a different address | Check the firewall for 80 from anywhere and `dig +short NAME` against the VM address |
| certbot: `Could not automatically find a matching server block` | `server_name` is still `_` | Set `server_name NAME;`, `nginx -t`, reload, and retry |
| Rate-limit error from the CA | Many attempts, or a busy shared domain | Wait, rehearse with `--test-cert`, or use your own domain |
| SSH stops working after a while | Your home address changed and the `/32` rule is stale | Update the rule, or switch to an identity-based session |
| "I deleted the VM" but a charge appears | Disk or reserved address remained; or the resource is in a region you forgot | Per-service listings in every region you used; delete leftovers |
| Deleting the firewall fails with "in use" | The VM still references it | Terminate the VM and wait, then delete the rule set |
| DNS record left behind | The name still points at an address that will be reused | Delete records as part of cleanup |
| Private key or token pasted into user-data | User-data is readable by others and by the VM's metadata service | Only public material belongs there; rotate anything that was pasted |

**Provider note.** Flags, image names and sizes in the lab README were written from documented syntax and not executed; if a flag is rejected, read the CLI's own help and the current documentation.

## 10. Best practices

- **Tag at creation, not afterwards.** `lab=c16-lab12` on every object, so cleanup is a query.
- **Set the budget alert before the first resource** and look at the cost page the next day.
- **Delete the same day.** If you must stop part-way, terminate the VM first and finish the proof later.
- **Expose the minimum:** 80 and 443 to everyone, 22 to one `/32` or to nobody; prefer identity-based sessions.
- **Reuse the same bootstrap file** locally and in the cloud so that behaviour does not differ by environment.
- **Automate renewal and monitor expiry** from outside the VM; do not rely on a calendar reminder or on emails from the CA.
- **Keep secrets out of user-data**, and require session-token (IMDSv2-style) metadata access where the provider offers it.
- **Write the steps down as you go**, because this lab is the manual version of what you will script in C13 and extend in project P06.
- **Verify claims about price and free tier on the day** you use them; they change.

## 11. Knowledge check

Answers are in `exercises/L12_answers.md`.

1. **Multiple choice.** Which firewall rule set is the best starting point for a public Brewbase web VM? (a) 22, 80 and 443 from `0.0.0.0/0`. (b) 80 and 443 from `0.0.0.0/0`, 22 from your own `/32`. (c) 80 from `0.0.0.0/0` only, because HTTPS is automatic. (d) All ports from your own address and none from anywhere else.
2. **Multiple choice.** The ACME HTTP-01 challenge fails with a timeout. What is the most likely cause? (a) The certificate is too long. (b) Port 80 is not reachable from the internet. (c) The VM has too little memory. (d) The private key was lost.
3. **Conceptual.** Explain why a certificate is issued for a name and not for the VM's IP address in this lab, and what the CA checks before it issues one.
4. **Scenario.** You stop (not terminate) the lab VM on Friday evening. Name three charges that might continue over the weekend and one command-line check for each of two of them.
5. **Scenario.** Your SSH connection starts timing out on Tuesday although it worked on Monday and the VM is healthy. Give the most likely cause and two fixes, one quick and one durable.
6. **Practical.** Write the order of the delete commands for the AWS example in section 7.5 and say what each listing must show afterwards. Why must the order be that way?
7. **Conceptual.** A teammate says "certificates last 90 days, so I set a calendar reminder." Give two reasons that this plan is fragile and name the mechanism and the monitoring that replace it.
8. **Scenario.** Compute the monthly cost of one public IPv4 address at USD 0.005 per hour for a 730-hour month, and say what else would be on the bill for a forgotten lab VM. State why you must verify the price before relying on it.

## 12. Practical assignment

**Assignment: make the deployment repeatable and the cleanup automatic.**

Whether you ran the lab on a real account or as a documented walkthrough, produce a small package called `brewbase-vm-runbook/` that another learner could follow without you.

1. **`deploy.md`:** the exact ordered commands for one provider of your choice with every placeholder named (region, key name, domain), the free-tier eligibility check and its date, and the expected result after each step.
2. **`cleanup.sh`:** a Bash script for the same provider that deletes by tag (or by resource group or project), waits for completion, then runs the verification listings and exits non-zero if any lab-tagged resource remains. It must refuse to run unless the tag value is set, and it must print each command before running it. Use `echo` as a dry-run mode (`DRY_RUN=1`).
3. **`cost-note.md`:** one page estimating the cost of the lab if it were forgotten for a month, with each line item (compute, disk, public IPv4 address, data transfer) priced from the provider's pricing page with the date and the URL, and the budget thresholds that would alert you.
4. **`next-steps.md`:** the steps you would automate in Terraform (C13) and the resources you tagged to make that easy. This is stage 1 of project P06.

**Acceptance criteria (testable):**

- `bash -n cleanup.sh` passes; with `DRY_RUN=1` the script prints every delete and verification command and deletes nothing; without the tag variable it exits non-zero.
- The script's verification part checks at least the VM, the disks and the addresses (or the resource group or project) and fails if any remain.
- `deploy.md` contains no secret, key or account number, and uses a restricted source for SSH or an identity-based session.
- `cost-note.md` lists at least four items, each with a source and date, and its total is arithmetically correct.
- `next-steps.md` lists at least five resources that would become Terraform resources.

Hints are in `exercises/L12_hints.md`; the reference solution is in `exercises/L12_solution.md`.

## 13. Lesson summary

- A single public web VM involves a VM, a disk, a public address, firewall rules and DNS records; each can be forgotten and each can bill.
- Check free-tier eligibility in the console on the day; offers and prices change.
- Open 80 and 443 to the world and 22 only to your own address, or use an identity-based session and open nothing for administration.
- Reuse the same cloud-init file locally and in the cloud so the environment does not change the result.
- TLS certificates are issued for names after the CA proves you control the name, commonly through a request to port 80; the private key stays on the VM.
- Certificate lifetimes are getting shorter, so renewal must be automatic and monitored; test it with `certbot renew --dry-run`.
- A stopped VM can still cost money (disks, addresses); a terminated VM stops most charges only if its disk and any reserved address are deleted as well.
- Tag everything at creation, delete in dependency order, and keep the empty listings as proof.

## 14. Further learning

Optional. This lesson is complete without these.

- [AWS Free Tier](https://aws.amazon.com/free/) (Amazon Web Services): read the current terms before any hands-on AWS practice; the free-tier terms for new accounts changed in 2025.
- [Google Cloud Free Program](https://cloud.google.com/free) (Google Cloud): the Always Free limits and trial credit that make a zero-cost lab possible.
- [Azure for Students (and Azure free account)](https://azure.microsoft.com/en-us/free/students/) (Microsoft): credits and free services for students; check eligibility and terms.
