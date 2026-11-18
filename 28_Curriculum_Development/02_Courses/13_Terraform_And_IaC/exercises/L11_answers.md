# C13-L11 Provisioning a cloud network and compute: knowledge check answers

1. **(c).** An SSO profile gives short-lived credentials fetched after a browser login; nothing sensitive is stored in code. (a) and (b) put a long-lived key in Git-able files; (d) the root user should never be used for automation.

2. **(b).** A subnet is public because its route table sends `0.0.0.0/0` to an internet gateway. Names and security groups do not change routing, and a public IP on an instance is useless without the route.

3. `"10.42.3.0/24"`. A /16 plus 8 extra bits is a /24, and slice number 3 follows slices 0, 1 and 2. A /24 has 2^8 = 256 addresses (AWS reserves 5 in each subnet, so 251 are usable; either answer with that remark is accepted).

4. Because the budget must exist before anything can cost money and must keep alerting while you destroy the rest. With a separate state you can destroy the stack without touching the budget, and you cannot accidentally remove the alert with the same command that removes the resources. (The alternative, one configuration with `-target`, is error-prone.)

5. Check the plan for `forces replacement`: the instance will be recreated, so its public IP changes and anything stored on its disks is lost. Options: accept it for a throwaway bench; use an Elastic IP or load balancer in front so the address is stable; bake the change into an image and roll instances one at a time (C13-L13); move durable data to a separate volume or database. Never accept the replacement just because the diff looks small.

6. (1) Eventual consistency: the tagging API lags, and the resource is already gone; wait a few minutes and query again, and confirm with `aws ec2 describe-vpcs --filters Name=tag:project,Values=c13-lab11`. (2) The VPC was not created by this state, or was created by hand or another stack with the same tag; compare the VPC ID with `terraform state list`/`show`, and check CloudTrail or the console for who created it. A third acceptable answer: a dependent resource created outside Terraform blocks it; the destroy would then have failed, so look at the destroy output.

7. A budget is an alert, not a cap: billing data arrives hours late and nothing is stopped when the threshold passes. Controls that actually limit exposure: tight IAM permissions (nobody can create expensive resources), service quotas or organisation policies that deny expensive instance types, automated cleanup of tagged resources past their expiry date, or a prepaid or credit-only free plan that closes the account at the limit. Any two reasoned controls earn the mark.

8. ```hcl
   variable "allowed_cidr" {
     type = string
     validation {
       condition     = can(cidrhost(var.allowed_cidr, 0)) && var.allowed_cidr != "0.0.0.0/0"
       error_message = "allowed_cidr must be a valid CIDR and must not be 0.0.0.0/0."
     }
   }
   ```
   `can(cidrhost(...))` is true only for a valid CIDR. Accept `cidrnetmask` or a regex if the condition rejects `0.0.0.0/0` and malformed input.

9. NAT gateway: 0.045 x 24 x 30 = USD 32.40 per 30-day month, before data processing charges (about USD 1.08 per day). Public IPv4 address: 0.005 x 24 x 30 = USD 3.60 per month. (Prices are those read from the AWS VPC pricing page for this lesson; check the page for current values.)

10. (1) `/var/log/cloud-init-output.log` and `cloud-init status --long` for errors in the `runcmd` or package steps. (2) `systemctl status docker` and `journalctl -u docker` to see whether Docker started. (3) Outbound connectivity: the instance needs a route and a public IP (or NAT) to download packages and the image; check the route table, the egress rule and `curl -I https://registry-1.docker.io/v2/`. Also acceptable: `docker ps -a` and `docker logs brewbase-web` for a container that started and exited; `cat /var/lib/cloud/instance/user-data.txt` to confirm the data arrived.
