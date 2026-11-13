# C16-LAB12 Deploy, secure and delete Brewbase web on a real cloud VM

> Lesson: [C16-L12 First real deployment: Brewbase web on a cloud VM](../../lessons/L12_First_Real_Deployment_Brewbase_Web_On_A_Cloud_VM.md) · Tier: `cloud-free` · About 150 minutes · Status: draft · Manual lab

## COST WARNING (read first)

- **Free if you finish and delete the same day** and stay inside your account's free-tier or trial-credit limits. Free-tier rules changed recently (for AWS, new accounts get a credit-based free plan for a limited period; see DEP-17) and differ per provider, so **check the current terms in the console before you start** and pick a size the console marks as eligible.
- **If you forget:** roughly USD 3-10 per month for a small VM plus a public IPv4 address (the course's estimate; verify current prices on the provider's pricing page). Several providers charge for a public IPv4 address even when the VM is stopped.
- **Prerequisite:** the budget alert from C16-LAB04 must exist **before** you create anything. If it does not, stop and do that first.
- Use only one provider. Do not create a database, load balancer, NAT gateway or any other service in this lab.
- Everything you create gets the tag or label `lab=c16-lab12` so that cleanup can be verified.

## Objective

Launch one small VM from the cloud-init file used in LAB05, allow HTTP and HTTPS from anywhere and SSH only from your own IP address (or no SSH, using the provider session tool), publish it under a DNS name, obtain a TLS certificate with an ACME client, test with `curl`, then delete everything and prove with CLI output that nothing billable remains.

## Environment and cost

A free-tier or trial account with AWS, Azure or Google Cloud, its CLI installed and logged in with a non-root identity, `curl`, `openssl` and an SSH key pair (`ssh-keygen -t ed25519`). A DNS name: either a domain you own, or a wildcard-DNS service such as sslip.io where `203-0-113-10.sslip.io`-style names resolve to the embedded address (a third-party service; certificate authorities apply rate limits to shared domains, so it can fail on a busy day; verify it is still available). Never put credentials or keys into the cloud-init file or the lesson repository.

## Prerequisites

C16-L04 (account, budget alert, IAM), C16-L05 (cloud-init), C16-L09 (firewalls), C04-L12 and C04-L15 (DNS, TLS). The cloud-init file from LAB05; if you do not have it use `files/brewbase-web.cloud-init.yaml` (installs nginx, writes a Brewbase page, `server_name _`).

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| aws CLI v2, or az CLI, or gcloud CLI | current release | check `--help` for the flags below; they change |
| Ubuntu image | 24.04 LTS | |
| certbot (nginx plugin) | from Ubuntu 24.04 packages | ACME client; renewal runs from a systemd timer |
| curl, openssl | any | `files/check_site.sh` |

## What you will build (sketch)

```text
you --DNS name--> public IP --> [firewall: 80/443 from anywhere, 22 from your IP only] --> VM (nginx + TLS)
every resource tagged lab=c16-lab12, all deleted at the end
```

## Steps

Replace `<REGION>` with a region the console shows as free-tier eligible for you, and `<MYIP>` with your public address (`curl -s https://checkip.amazonaws.com` or any similar service) followed by `/32`.

### Step 1: preflight

Confirm the budget alert exists, note the region, and confirm what the console says is free for your account. Write down the time you started; you will delete the lab the same day.

### Step 2: create the firewall and the VM (choose one provider)

**AWS (default VPC)**

```bash
export AWS_DEFAULT_REGION=<REGION>
AMI=$(aws ssm get-parameter --name /aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id --query Parameter.Value --output text)
SG=$(aws ec2 create-security-group --group-name c16-lab12 --description "C16 LAB12" --tag-specifications 'ResourceType=security-group,Tags=[{Key=lab,Value=c16-lab12}]' --query GroupId --output text)
aws ec2 authorize-security-group-ingress --group-id $SG --protocol tcp --port 80 --cidr 0.0.0.0/0
aws ec2 authorize-security-group-ingress --group-id $SG --protocol tcp --port 443 --cidr 0.0.0.0/0
aws ec2 authorize-security-group-ingress --group-id $SG --protocol tcp --port 22 --cidr <MYIP>
aws ec2 run-instances --image-id $AMI --instance-type t3.micro --key-name <YOUR_KEY_PAIR> --security-group-ids $SG \
  --user-data file://files/brewbase-web.cloud-init.yaml --metadata-options HttpTokens=required \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=lab,Value=c16-lab12}]' --query 'Instances[0].InstanceId' --output text
```

(`t3.micro` or `t2.micro`: use whichever the console marks free-tier eligible. The default VPC gives the instance a public IPv4 address automatically; verify this in the console.)

**Azure**

```bash
az group create --name c16-lab12-rg --location <REGION> --tags lab=c16-lab12
az vm create --resource-group c16-lab12-rg --name brewbase-web --image Ubuntu2404 --size Standard_B1s \
  --admin-username brewops --ssh-key-values ~/.ssh/id_ed25519.pub --custom-data files/brewbase-web.cloud-init.yaml \
  --public-ip-sku Standard --nsg-rule NONE --tags lab=c16-lab12
az vm open-port --resource-group c16-lab12-rg --name brewbase-web --port 80 --priority 900
az vm open-port --resource-group c16-lab12-rg --name brewbase-web --port 443 --priority 901
az network nsg rule create --resource-group c16-lab12-rg --nsg-name brewbase-webNSG --name ssh-mine --priority 910 \
  --access Allow --protocol Tcp --destination-port-ranges 22 --source-address-prefixes <MYIP>
```

(If the image alias `Ubuntu2404` is rejected, list current aliases with `az vm image list --output table`. If `Standard_B1s` is unavailable in your region, ask the console for an eligible size. The NSG name above is what the CLI usually generates; confirm with `az network nsg list -g c16-lab12-rg -o table`.)

**Google Cloud**

```bash
gcloud config set compute/zone <ZONE>
gcloud compute firewall-rules create c16-lab12-web --allow=tcp:80,tcp:443 --target-tags=c16-lab12-web
gcloud compute firewall-rules create c16-lab12-ssh --allow=tcp:22 --source-ranges=<MYIP> --target-tags=c16-lab12-web
gcloud compute instances create brewbase-web --machine-type=e2-micro --image-family=ubuntu-2404-lts-amd64 --image-project=ubuntu-os-cloud \
  --tags=c16-lab12-web --labels=lab=c16-lab12 --metadata-from-file=user-data=files/brewbase-web.cloud-init.yaml
```

(Use the machine type your free program covers. For no open SSH port at all, skip the `ssh` rule and use `gcloud compute ssh brewbase-web --tunnel-through-iap` after allowing the IAP range, per the provider documentation.)

### Step 3: wait for first boot and test by IP

Find the public IP (`aws ec2 describe-instances --filters Name=tag:lab,Values=c16-lab12 --query 'Reservations[].Instances[].PublicIpAddress' --output text`, `az vm show -d -g c16-lab12-rg -n brewbase-web --query publicIps -o tsv`, or `gcloud compute instances describe brewbase-web --format='get(networkInterfaces[0].accessConfigs[0].natIP)'`). After one to three minutes:

```bash
curl -s http://<PUBLIC_IP>/ | head -3
```

Expected: HTML containing `Brewbase`. If not, use what you learned in C16-L07: console output, then `ssh <user>@<IP> 'cloud-init status --long; sudo tail -50 /var/log/cloud-init-output.log'`.

### Step 4: publish a DNS name

Either create an `A` record for `brewbase.<yourdomain>` pointing to the IP (and an `AAAA` record only if the VM has an IPv6 address), or use a wildcard-DNS name such as `<IP with dashes>.sslip.io`. Check: `dig +short NAME` returns the IP. Short TTLs (for example 300 seconds) make cleanup easier.

### Step 5: set the server name and get a certificate

```bash
ssh <user>@<IP>
sudo sed -i "s/server_name _;/server_name NAME;/" /etc/nginx/conf.d/brewbase.conf
sudo nginx -t && sudo systemctl reload nginx
sudo certbot --nginx -d NAME --agree-tos --register-unsafely-without-email --redirect --non-interactive
sudo certbot renew --dry-run
systemctl list-timers | grep -i certbot
```

Expected: a success message from certbot naming the certificate path, `Congratulations, all simulated renewals succeeded` from the dry run, and a timer entry. Rehearse with `--test-cert` first if you worry about rate limits (certificates from the staging CA are not trusted by browsers). Without an email address you will not be warned about expiry; automated renewal and monitoring are the safety net (see DEP-73: the CA no longer sends expiry emails; certificate lifetimes are shrinking, so renewal must work unattended).

### Step 6: verify from your own machine

```bash
bash files/check_site.sh NAME
```

Expected: `PASS` for the HTTP redirect, the trusted HTTPS page and the certificate validity; `INFO` lines for issuer and expiry date. Open the site in a browser and look at the certificate details.

### Step 7: prove the restriction

From a different network (phone hotspot), `nc -zv -w 3 NAME 22` must time out; from your allowed address SSH works. If you chose no-SSH, show that there is no inbound rule for port 22 in the firewall listing.

### Step 8: delete everything

**AWS**

```bash
aws ec2 terminate-instances --instance-ids <INSTANCE_ID>
aws ec2 wait instance-terminated --instance-ids <INSTANCE_ID>
aws ec2 delete-security-group --group-id $SG
```

**Azure**

```bash
az group delete --name c16-lab12-rg --yes --no-wait
```

**Google Cloud**

```bash
gcloud compute instances delete brewbase-web --quiet
gcloud compute firewall-rules delete c16-lab12-web c16-lab12-ssh --quiet
```

Delete the DNS records you created. Also delete any Elastic/static IP you allocated separately, and any snapshots or images.

### Step 9: prove nothing billable remains

```bash
aws ec2 describe-instances --filters Name=tag:lab,Values=c16-lab12 --query 'Reservations[].Instances[].State.Name' --output text
aws ec2 describe-volumes --filters Name=tag:lab,Values=c16-lab12 --query 'Volumes[].VolumeId' --output text
aws ec2 describe-addresses --query 'Addresses[].PublicIp' --output text
aws ec2 describe-security-groups --filters Name=group-name,Values=c16-lab12 --query 'SecurityGroups[].GroupId' --output text
```

(AWS: a terminated instance can stay listed for about an hour with state `terminated`; that is not billable. The volume and address lists must be empty.)

```bash
az group exists --name c16-lab12-rg          # must print false once deletion finishes
az resource list --tag lab=c16-lab12 -o table  # must be empty
```

```bash
gcloud compute instances list --filter="labels.lab=c16-lab12"
gcloud compute disks list --filter="labels.lab=c16-lab12"
gcloud compute addresses list
gcloud compute firewall-rules list --filter="name~c16-lab12"
```

Expected: no rows from any list. Next day, look at the provider's cost page: it should show no running resources for the lab. Keep the empty listings as your evidence.

## Validation

Manual. A person (you, then a reviewer) checks: Step 6 output shows PASS lines; Step 7 evidence; Step 9 listings are empty; the budget alert exists. Record the run in the course review log.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `curl` by IP times out | firewall rule missing, or wrong source range | list the rule set; allow 80 from `0.0.0.0/0` |
| `curl` by IP works, by name fails | DNS not propagated or wrong record | `dig +short NAME`; wait out the TTL; check for a typo |
| certbot: `Could not automatically find a matching server block` | `server_name` still `_` | repeat the `sed` edit in Step 5, reload nginx |
| certbot: `Timeout during connect` or `Connection refused` | port 80 not reachable from the internet, or the name points elsewhere | recheck the firewall and the A record |
| certbot: rate limit error | too many attempts or a busy shared domain | wait, use `--test-cert` to rehearse, or use your own domain |
| `cloud-init status` shows `error` | user-data fault | C16-L07 method: read `/var/log/cloud-init-output.log` |
| Image or size rejected | names change or are region-limited | use the CLI listing commands in the Step 2 notes |

## Cleanup

Steps 8 and 9 are the cleanup. If you stop part-way, run Step 8 immediately and finish Step 9 later; do not leave a VM running overnight.

## Stretch goals

1. Add `Strict-Transport-Security` and check it with `curl -I`.
2. Use the provider's identity-based session tool instead of SSH and close port 22 entirely.
3. Write down the steps you would automate in Terraform (C13) and which resources you tagged to make that easy; this is stage 1 of project P06.
