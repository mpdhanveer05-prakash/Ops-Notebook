---
id: C24-L11
title: "Enterprise DNS and DHCP, and Linux in the domain"
course: C24
module: C24-M4
lesson_number: 11
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

DNS and DHCP are the services that break everything else when they fail. This lesson scales both to multiple sites, integrates a hybrid split-horizon DNS for cloud zones, and joins Linux servers to Active Directory using realmd and SSSD — allowing AD user accounts to log into Linux servers without a local account.

## 2. Prerequisites

- C24-L10: Enterprise Active Directory design
- C03-L12: Windows DNS and DHCP
- C03-L13: AD DNS integration
- C04-L25: DNS advanced configuration

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Design internal and external DNS with split-horizon, conditional forwarding to cloud resolvers and delegation
2. Design DHCP for many sites with failover, relays and IP address management
3. Join Linux servers to Active Directory with realmd and SSSD and control logon with AD groups
4. Evaluate an IP address management approach for the estate (spreadsheet versus NetBox)

## 4. Conceptual explanation

### Split-horizon DNS

Split-horizon serves different answers to the same query depending on the client's network:
- **Internal clients** resolve `app.brewbase.io` to the private IP (10.0.1.30)
- **External clients** (internet) resolve `app.brewbase.io` to the public IP

Implementation:
- Internal zone: AD-integrated zone in Windows DNS, authoritative for `brewbase.io` with private IPs
- External zone: hosted at a public DNS provider (Cloudflare, Route 53) with public IPs
- Internal clients resolve via AD DNS (10.0.1.10); they never reach the public authoritative server
- Split-horizon relies on resolver configuration, not zone blocking

### Conditional forwarding for hybrid DNS

When Brewbase resources are deployed in AWS (VPC private zone `brewbase.aws.internal`) or Azure (Private DNS zone `brewbase.azure.internal`), those names must be resolvable by on-premises clients.

```powershell
# Windows Server DNS: add conditional forwarder for AWS private zone
Add-DnsServerConditionalForwarderZone `
    -Name "brewbase.aws.internal" `
    -MasterServers @("10.200.0.2", "10.200.0.3")  # AWS Route 53 Resolver inbound endpoints
    -ReplicationScope "Forest"  # replicate to all DCs

# Check all conditional forwarders
Get-DnsServerConditionalForwarderZone
```

The reverse direction (AWS resolving on-premises names) requires AWS Route 53 Resolver outbound endpoints pointing to the AD DNS servers — configured in C18 (Azure) or C17 (AWS).

### DNS delegation

Delegation allows a child zone to have its own authoritative nameservers. For Brewbase:
- `brewbase.local` is authoritative on all AD DCs
- `cloud.brewbase.local` is delegated to a separate DNS namespace managed by the DevOps team (or a cloud-managed zone)

```powershell
# Delegate cloud.brewbase.local to nameservers ns1.cloud.brewbase.local and ns2.cloud.brewbase.local
Add-DnsServerZoneDelegation `
    -Name "brewbase.local" `
    -ChildZoneName "cloud" `
    -NameServer "ns1.cloud.brewbase.local" `
    -IPAddress "10.0.1.100"
```

### DNS resilience

For enterprise DNS resilience:
- Every site has at least one AD-integrated DC that is also a DNS server
- DNS servers are on the AD-integrated zone — changes propagate via AD replication (not zone transfers)
- Clients use two DNS servers: the local site DC and the primary DC as fallback
- Monitor DNS resolution from each site: `Resolve-DnsName -Name "brew-dc01.brewbase.local" -Server 10.1.1.10`

### DHCP design at scale

```
Single DHCP server with many scopes:
  HQ scope: 10.0.100.0/24, range .50-.254, router 10.0.100.1
  DC1 scope: 10.0.1.0/24, range .50-.254, router 10.0.1.1
  Shops: via relay agents
```

**DHCP relay (IP helper):** Shops have no local DHCP server; DHCP requests are forwarded by the shop router to the central DHCP server.

```powershell
# Configure DHCP server on brew-dc01
Install-WindowsFeature DHCP -IncludeManagementTools

# Authorize the DHCP server in AD (required before it can serve leases)
Add-DhcpServerInDC -DnsName brew-dc01.brewbase.local -IPAddress 10.0.1.10

# Create scopes
Add-DhcpServerV4Scope -Name "DC1-Servers" `
    -StartRange 10.0.1.50 -EndRange 10.0.1.200 `
    -SubnetMask 255.255.255.0 `
    -LeaseDuration (New-TimeSpan -Days 1)

# Set scope options (router and DNS)
Set-DhcpServerV4OptionValue -ScopeId "10.0.1.0" `
    -DnsDomain brewbase.local `
    -DnsServer @(10.0.1.10, 10.0.100.10) `
    -Router 10.0.1.1
```

**DHCP failover:** A DHCP failover pair shares lease information. If one server is unavailable, the other continues serving leases.

```powershell
# Configure DHCP failover between brew-dc01 and brew-dc02
Add-DhcpServerv4Failover `
    -Name "DC1-HQ-Failover" `
    -PartnerServer brew-dc02 `
    -ScopeId @("10.0.1.0", "10.0.100.0") `
    -Mode LoadBalance `
    -LoadBalancePercent 50 `
    -MaxClientLeadTime (New-TimeSpan -Hours 1) `
    -AutoStateTransition $true `
    -StateSwitchInterval (New-TimeSpan -Minutes 10)
```

### IPAM: spreadsheet vs NetBox

IP Address Management (IPAM) tracks which IPs are allocated, to what, and in which subnet. Without IPAM:
- Engineers guess at available IPs → address conflicts
- Decommissioned server IPs stay "in use" in anyone's memory → never reused
- Subnet utilisation is unknown → subnets fill without warning

**Spreadsheet IPAM:** Works for small estates (< 200 addresses). No API; no automation. Easy to get out of sync.

**NetBox:** Open-source IPAM with:
- Prefix and IP address tracking
- VLAN management
- Device and VM associations
- API (REST + GraphQL) — Ansible and Terraform can query available IPs dynamically
- RBAC (teams can only see their own prefixes)

For the Brewbase lab: a YAML file serves as a lightweight NetBox replacement; the production recommendation is NetBox.

```yaml
# ipam/prefixes.yaml (lab equivalent of NetBox)
prefixes:
  - prefix: 10.0.1.0/24
    site: dc1
    description: "DC1 Servers"
    vlan: 20
    gateway: 10.0.1.1
    dns_servers: [10.0.1.10, 10.0.100.10]

  - prefix: 10.0.2.0/24
    site: dc1
    description: "DC1 Storage network"
    vlan: 30

ip_addresses:
  - address: 10.0.1.10
    hostname: brew-dc01
    role: active-directory-dc
    prefix: 10.0.1.0/24
    mac: "00:50:56:11:00:10"
```

### Joining Linux to Active Directory with realmd

realmd is a D-Bus service that handles domain join and discovery automatically, calling sssd (or winbind) for the actual AD integration.

```bash
# Install required packages
dnf install realmd sssd sssd-ad samba-common-tools adcli  # Rocky Linux
apt install realmd sssd sssd-ad samba-common libpam-sss libnss-sss adcli  # Ubuntu

# Discover the domain (SRV records in DNS)
realm discover brewbase.local
# brewbase.local
#   type: kerberos
#   realm-name: BREWBASE.LOCAL
#   domain-name: brewbase.local
#   configured: no
#   server-software: active-directory
#   client-software: sssd

# Join the domain (requires a domain admin account)
realm join -U Administrator brewbase.local

# Verify join
realm list
# brewbase.local
#   type: kerberos
#   realm-name: BREWBASE.LOCAL
#   domain-name: brewbase.local
#   configured: kerberos-member
#   kerberos-member: sssd
#   login-formats: %U@brewbase.local

# Test AD user lookup
id t1-jsmith@brewbase.local
# uid=1234567890(t1-jsmith@brewbase.local) gid=1234567890(domain users@brewbase.local) groups=...
```

### Controlling logon with AD groups

By default, all AD users can log on to a domain-joined Linux server. Restrict this:

```bash
# /etc/sssd/sssd.conf (or modify with realm)
[domain/brewbase.local]
access_provider = simple
simple_allow_groups = linux-admins@brewbase.local, orders-team@brewbase.local

# Apply and restart
realm deny --all  # blocks all AD users by default
realm permit -g "linux-admins@brewbase.local"  # allow this group
realm permit -g "orders-team@brewbase.local"
```

### sudo access via AD groups

```bash
# /etc/sudoers.d/99-ad-groups
# (use visudo or drop in /etc/sudoers.d/)
%linux-admins\@brewbase.local ALL=(ALL) NOPASSWD: ALL
%orders-team\@brewbase.local ALL=(ALL) /usr/bin/systemctl restart orders-api
```

### DNS dynamic updates from Linux clients

After domain join, Linux clients should register their hostnames in AD DNS:

```bash
# Check if the Linux host registered in DNS
host brew-orders01.brewbase.local 10.0.1.10
# brew-orders01.brewbase.local has address 10.0.1.20

# If not registered, trigger dynamic update via SSSD
sssctl user-checks administrator@brewbase.local  # triggers DNS update

# Manual registration with nsupdate
kinit Administrator@BREWBASE.LOCAL
nsupdate -g << 'EOF'
server 10.0.1.10
update add brew-orders01.brewbase.local 3600 A 10.0.1.20
send
EOF
```

## 5. Architecture and working principles

```mermaid
graph TD
    ADDNS["AD-integrated DNS\nbrew-dc01, brew-dc02\n(brewbase.local zone)"]
    CONDFWD["Conditional Forwarder\nbrew-dc01 → 10.200.0.2\n(brewbase.aws.internal)"]
    DHCPFAIL["DHCP Failover pair\nbrew-dc01 ↔ brew-dc02"]
    REALMD["realmd + SSSD\nLinux domain join"]
    ADGROUP["AD Group: linux-admins\n(controls Linux logon)"]

    ADDNS --> CONDFWD
    DHCPFAIL --> ADDNS
    REALMD --> ADDNS
    REALMD --> ADGROUP

    style ADDNS fill:#1565c0,color:#fff
    style REALMD fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The forgotten conditional forwarder that broke cloud deployments:** A team deployed a new service in an AWS VPC with a private DNS zone `api.brewbase.aws.internal`. On-premises clients could not resolve it. The conditional forwarder in AD DNS had been added to DC1 but not replicated to DC2 (the engineer used scope `None` instead of `Forest`). Half the clients resolved correctly (via DC1); half got NXDOMAIN (via DC2). Fix: recreate the forwarder with `-ReplicationScope Forest`. Monitor: regular `Resolve-DnsName` from multiple DCs and from a Linux client.

**The DHCP failover split-brain:** Two DHCP servers in a failover pair lost communication (the management network between sites was interrupted for 20 minutes). Both servers entered `PARTNER_DOWN` state after the state switch interval and started serving the entire scope (100% of addresses each). When the link was restored, both servers had given out overlapping leases. 15 clients had address conflicts. Fix: set a longer `StateSwitchInterval` (1 hour instead of 10 minutes) so a brief interruption does not trigger full failover.

**The Linux server that couldn't log in after AD password change:** A developer changed their AD password on Monday. They could not SSH into `brew-orders01` with the new password until Tuesday morning. The SSSD offline cache on `brew-orders01` still had the old password hash. `sssd` caches credentials for offline use; with the cache valid, it used the cached (old) password. Fix: `sssctl cache-remove` on the server or `systemctl restart sssd`; configure shorter cache timeout (`offline_credentials_expiration = 2` hours in sssd.conf).

## 7. Technical demonstration

```bash
# Full Linux domain join and verification

# Step 1: Pre-checks
# DNS resolves the AD domain
nslookup brewbase.local 10.0.1.10
dig SRV _ldap._tcp.brewbase.local @10.0.1.10

# NTP synchronised (within 5 minutes of the DC)
timedatectl status | grep -E "NTP|sync"
chronyc tracking | grep "RMS offset"

# Step 2: Join
realm join -U Administrator@BREWBASE.LOCAL brewbase.local
# Password: (enter domain admin password)

# Step 3: Verify
realm list
getent passwd t1-jsmith@brewbase.local  # lookup user

# Step 4: Restrict logon
realm deny --all
realm permit -g "linux-admins@brewbase.local"

# Step 5: Test SSH
# (from another machine)
ssh t1-jsmith@brewbase.local@brew-orders01.brewbase.local

# Step 6: Test sudo
sudo systemctl status sshd  # for a linux-admins member: should succeed
```

## 8. Hands-on lab

**Lab C24-LAB11: Bring the Linux fleet into the domain**

Join two Rocky Linux and one Ubuntu server to `brewbase.local` with realmd and SSSD, restrict logon to the `linux-admins` and `orders-team` AD groups, configure a conditional forwarder for a mock cloud zone, and record all subnets and IPs in the YAML IPAM file.

**Success criteria:**
- `realm list` shows all three servers as `kerberos-member`
- AD user in `linux-admins` group can SSH and sudo; user not in group cannot SSH
- `Resolve-DnsName` for the cloud zone (`mock.brewbase.cloud.internal`) resolves correctly from an AD DNS server
- `ipam/prefixes.yaml` contains correct entries for all configured subnets

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Linux time out of sync at domain join | `realm join` fails: "Cannot join domain: Failed to join the domain" | `chronyc makestep` or `timedatectl set-ntp true`; verify offset < 300 seconds |
| Conditional forwarder scope `None` instead of `Forest` | Only the DC where the forwarder was added resolves the cloud zone | Recreate: `Add-DnsServerConditionalForwarderZone -ReplicationScope "Forest"` |
| SSSD not configured to allow AD groups | All AD users are denied or all are allowed | Use `realm permit -g` to add allowed groups; verify with `sssctl user-checks <user>` |
| DHCP `StateSwitchInterval` too short | Brief WAN interruption triggers full failover; address conflicts | Set `StateSwitchInterval` to 60 minutes; monitor failover state with `Get-DhcpServerV4Failover` |

## 10. Best practices

1. **AD-integrated DNS only** — file-backed DNS zones are a secondary authoritative source; AD-integrated zones replicate with AD replication and have ACLs from AD.
2. **Conditional forwarders with Forest scope** — always; avoids per-DC configuration divergence.
3. **DHCP failover for all production scopes** — a single DHCP server is a SPOF for the entire network.
4. **realmd over manual Samba/winbind** — realmd handles SRV record discovery, Kerberos keytab, SSSD configuration automatically; much less error-prone than manual configuration.
5. **IPAM from day 1** — an IP address spreadsheet takes 30 minutes to create; rediscovering a 500-address estate after 3 years takes 2 days.

## 11. Knowledge check

1. Split-horizon DNS works by:
   a) Having two different domain names for internal and external use
   b) The internal DNS resolver (AD-integrated Windows DNS) serving private IP addresses for internal zone records while the public DNS provider (Cloudflare, Route 53) serves public IP addresses for the same names; the split is enforced by which resolver clients use — internal clients are configured to use the AD DNS server, never the public authoritative server
   c) Encrypting DNS responses for internal clients
   d) Using DNSSEC to authenticate internal DNS responses

2. `realm join` uses realmd which calls SSSD under the hood. SSSD provides:
   a) The AD connector that sets up DNS and DHCP
   b) Authentication (via Kerberos tickets), account lookup (via LDAP against AD) and group membership resolution for Linux PAM and NSS; it caches these results locally (the `sssdb`) so Linux servers can still authenticate users when the AD DC is temporarily unreachable; `sssd` is the replacement for `winbind` for most Linux domain join scenarios
   c) The SSH daemon that connects to AD
   d) A replacement for the Linux /etc/passwd file

3. A DHCP relay agent (IP helper) is needed at branch sites because:
   a) Branch sites use a different DHCP protocol version
   b) DHCP discovery uses broadcast packets (UDP broadcast to 255.255.255.255) that routers do not forward by default; the IP helper (configured on the branch router) listens for DHCP broadcasts, encapsulates them in a unicast packet addressed to the central DHCP server, and forwards them; without a relay, branch clients cannot reach a central DHCP server across a routed WAN link
   c) DHCP lease times are shorter at branch sites
   d) The central DHCP server must be configured separately for each branch

4. Restricting Linux SSH logon to AD group membership with `realm permit -g "linux-admins@brewbase.local"` works by:
   a) Adding the group members to `/etc/sudoers`
   b) Configuring the SSSD `access_provider = simple` with `simple_allow_groups` set to the specified group; when a user authenticates via SSH, PAM calls SSSD, which checks the user's AD group membership; if the user is not in an allowed group, the authentication is rejected with "Permission denied"; this is enforced without modifying any local configuration files for each user
   c) Generating local accounts for each group member
   d) Blocking SSH port 22 for non-group members at the firewall

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write an Ansible playbook that joins a fleet of Linux servers (defined in `estate/inventory.yaml`) to `brewbase.local` using realmd. The playbook should: install the required packages, configure the NTP server (pointing to `brew-dc01`), join the domain if not already joined, and configure SSSD to allow only the `linux-admins` and the server's own role group (e.g., `orders-team` for orders servers). Make the playbook idempotent.
2. Write a PowerShell script that audits DHCP scope utilisation across all scopes: for each scope, report the name, subnet, total addresses, used addresses, and % utilised. Alert (output a warning) if any scope exceeds 80% utilisation.
3. Research ISC DHCP vs Kea DHCP. ISC DHCP entered end-of-life in 2022; Kea is its successor. What features does Kea offer that ISC DHCP does not? What is the migration path? Should Brewbase's production DHCP (currently on Windows Server) be migrated to Kea? Write a recommendation.

## 13. Lesson summary

Split-horizon DNS serves private IPs to internal clients and public IPs externally, with clients directed to the correct resolver by configuration. Conditional forwarders (with Forest replication scope) route cloud private zone queries to cloud resolvers. DHCP at scale uses relays for remote sites and failover pairs for resilience; `StateSwitchInterval` prevents brief interruptions from triggering full failover. Linux domain join with realmd and SSSD handles Kerberos authentication, LDAP account lookup and credential caching; `realm permit -g` restricts logon to specific AD groups. IPAM (NetBox or YAML) is essential for avoiding address conflicts and tracking subnet utilisation.

## 14. Further learning

- [SSSD documentation](https://sssd.io/documentation.html)
- [realmd documentation](https://www.freedesktop.org/software/realmd/)
- [Windows Server DHCP documentation](https://learn.microsoft.com/en-us/windows-server/networking/technologies/dhcp/dhcp-top)
- [NetBox documentation](https://netbox.dev/docs/)
