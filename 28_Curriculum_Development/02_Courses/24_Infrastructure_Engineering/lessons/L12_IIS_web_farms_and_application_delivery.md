---
id: C24-L12
title: "IIS web farms and application delivery"
course: C24
module: C24-M4
lesson_number: 12
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

A single web server is a single point of failure and a capacity ceiling. Web farms place multiple servers behind a load balancer so traffic is distributed and no single server outage takes down the application. This lesson builds a Brewbase web farm: two IIS servers with shared configuration, an HAProxy front-end, and a deployment procedure that updates the farm without dropping a single request.

## 2. Prerequisites

- C24-L11: Enterprise DNS and DHCP, and Linux in the domain
- C03-L14: IIS installation and configuration
- C07-L06: Load balancing concepts

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Configure IIS Shared Configuration so all farm nodes serve identical site and application pool settings
2. Set up HAProxy as a software load balancer in front of two or more IIS servers
3. Use HAProxy ACLs and backends to route `/api/*` and `/app/*` requests to different server groups
4. Perform a zero-downtime rolling deployment across the farm using HAProxy's `disable server` / `enable server` admin socket

## 4. Conceptual explanation

### IIS Shared Configuration

IIS stores its configuration in `applicationHost.config` (and child files). In a single-server setup this is at `C:\Windows\System32\inetsrv\config\`. In a web farm, all servers must have identical configuration; changing a binding, application pool, or SSL certificate on one server must automatically apply to all servers.

**IIS Shared Configuration** exports the configuration to a network share and encrypts sensitive values (application pool passwords, SSL private key exports) with an AES key stored in a local file.

```powershell
# On the FIRST farm node (brew-web01): export configuration
# Step 1: Create the network share on a file server or NAS
# Assumed already created: \\brew-fs01\iis-config  NTFS ACL: IIS_IUSRS / SYSTEM read

# Step 2: Export shared config (opens GUI or use command-line equivalent)
# GUI: IIS Manager → Server → Shared Configuration → Export Configuration

# PowerShell equivalent
$exportPath = "\\brew-fs01\iis-config"
$aesKeyPath  = "C:\IIS-AES\brewbase-iis-aes.key"

# Export
& "$env:SystemRoot\System32\inetsrv\appcmd.exe" `
    lock config /section:system.webServer

# More commonly done in IIS Manager > Shared Configuration > Export
# Then enable on each node with the AES key

# Verify shared config is active
Get-WebConfigurationProperty -PSPath "IIS:" -Filter "/system.applicationHost" `
    -Name "configIsolation" | Select-Object *
```

**Step-by-step shared config setup:**
1. On `brew-web01`: IIS Manager → server node → Shared Configuration → Enable Shared Configuration. Export to `\\brew-fs01\iis-config` with a passphrase. This creates `applicationHost.config` and `administration.config` on the share plus the encryption key on the local server.
2. Copy the AES key file to `brew-web02` (securely — use a mapped drive or scp, not email).
3. On `brew-web02`: IIS Manager → Shared Configuration → Enable, point to `\\brew-fs01\iis-config`, provide the passphrase. IIS restarts and reads configuration from the share.
4. Any configuration change made on either node is now reflected across the farm.

**What is NOT shared:** SSL certificate private keys (must be exported and imported to each server), machine keys (each server should have its own for session affinity purposes unless you use a centralised session store).

### Application content deployment

Content (HTML, DLLs, assets) must be identical on all farm nodes. Options:
- **DFS-R (Distributed File System Replication):** Windows-native; replicates a folder tree across servers. Good for static assets.
- **Deployment pipeline:** CI/CD (GitHub Actions, Azure DevOps) deploys to each server in sequence.
- **Network share:** Sites run directly from `\\brew-fs01\www-brewbase` (slow I/O under load; not recommended for production).

### HAProxy as a software load balancer

HAProxy is a high-performance TCP/HTTP load balancer and proxy. On Linux it runs as a service; it uses a configuration file (`/etc/haproxy/haproxy.cfg`) divided into:
- `global`: process-level settings (logging, maxconn, stats socket path)
- `defaults`: defaults inherited by all frontends and backends
- `frontend`: listens on a port; routes traffic to backends based on ACLs
- `backend`: defines a pool of servers with health checks and load-balancing algorithm

```
# /etc/haproxy/haproxy.cfg — Brewbase web farm

global
    log /dev/log local0
    maxconn 50000
    stats socket /run/haproxy/admin.sock mode 660 level admin expose-fd listeners
    stats timeout 30s
    user haproxy
    group haproxy
    daemon

defaults
    log     global
    mode    http
    option  httplog
    option  dontlognull
    option  forwardfor
    option  http-server-close
    timeout connect 5s
    timeout client  30s
    timeout server  30s
    retries 3
    errorfile 503 /etc/haproxy/errors/503.http

# Single frontend: listen on 80 and 443
frontend http-in
    bind *:80
    bind *:443 ssl crt /etc/ssl/brewbase/brewbase.pem
    http-request redirect scheme https unless { ssl_fc }

    # ACL-based routing
    acl is_api  path_beg /api/
    acl is_static path_beg /static/

    use_backend api-servers  if is_api
    use_backend static-servers if is_static
    default_backend web-servers

backend web-servers
    balance roundrobin
    option httpchk GET /health HTTP/1.1\r\nHost:\ brewbase.local
    http-check expect status 200
    server web01 10.0.1.30:80 check inter 5s rise 2 fall 3
    server web02 10.0.1.31:80 check inter 5s rise 2 fall 3

backend api-servers
    balance leastconn
    option httpchk GET /api/health HTTP/1.1\r\nHost:\ brewbase.local
    http-check expect status 200
    server api01 10.0.1.40:8080 check inter 5s rise 2 fall 3
    server api02 10.0.1.41:8080 check inter 5s rise 2 fall 3

backend static-servers
    balance roundrobin
    server cdn01 10.0.1.50:80 check
    server cdn02 10.0.1.51:80 check

listen stats
    bind *:8404
    stats enable
    stats uri /haproxy-stats
    stats refresh 10s
    stats auth admin:ChangeMeNow
```

### Health checks

HAProxy health checks send an HTTP request to each server at the configured interval. If a server fails 3 consecutive checks (`fall 3`), HAProxy removes it from the pool and stops sending traffic. When it passes 2 consecutive checks (`rise 2`), it is re-added. Configure a lightweight `/health` endpoint on each IIS server:

```xml
<!-- web.config entry for /health endpoint -->
<system.webServer>
  <handlers>
    <add name="HealthCheck" verb="GET" path="/health"
         type="System.Web.Handlers.TransferRequestHandler"
         preCondition="integratedMode,runtimeVersionv4.0" />
  </handlers>
</system.webServer>
```

Or use a simple ASPX/static file at `/health` returning HTTP 200 with no authentication.

### Zero-downtime rolling deployment

HAProxy's admin socket allows runtime server state changes without reloading the config file:

```bash
# Step 1: Disable web01 from the pool (HAProxy stops sending new requests; active requests finish)
echo "disable server web-servers/web01" | socat stdio /run/haproxy/admin.sock

# Step 2: Wait for active sessions to drain
echo "show info" | socat stdio /run/haproxy/admin.sock | grep CurrConns

# Step 3: Deploy new version to web01
# (Invoke CI/CD deployment, or run robocopy / msdeploy against web01)
Invoke-Command -ComputerName brew-web01 -ScriptBlock {
    Stop-WebSite -Name "BrewbaseApp"
    # (robocopy or msdeploy deploys new files)
    Start-WebSite -Name "BrewbaseApp"
}

# Step 4: Verify web01 is healthy
curl -s -o /dev/null -w "%{http_code}" http://10.0.1.30/health
# 200

# Step 5: Re-enable web01
echo "enable server web-servers/web01" | socat stdio /run/haproxy/admin.sock

# Repeat for web02
```

### Session affinity (sticky sessions)

If the application stores session state in memory (not in a shared store like Redis), all requests from the same client must go to the same server. HAProxy supports cookie-based stickiness:

```
backend web-servers
    balance roundrobin
    cookie SERVERID insert indirect nocache
    server web01 10.0.1.30:80 check cookie web01
    server web02 10.0.1.31:80 check cookie web02
```

HAProxy inserts a `Set-Cookie: SERVERID=web01` header on the first response; all subsequent requests from that client carry the cookie and are routed to `web01`. This is a workaround: shared session storage (Redis, SQL Server Session State) is the correct long-term fix.

## 5. Architecture and working principles

```mermaid
graph TD
    CLIENT["Client browsers\nand API consumers"]
    LB["HAProxy\nbrew-proxy01\n10.0.1.20"]
    WEB01["IIS brew-web01\n10.0.1.30"]
    WEB02["IIS brew-web02\n10.0.1.31"]
    SHARE["Shared Configuration\n\\\\brew-fs01\\iis-config"]
    APP["Application content\n(DFS-R or CI/CD deploy)"]

    CLIENT --> LB
    LB -->|"roundrobin\nhealthcheck /health"| WEB01
    LB -->|"roundrobin\nhealthcheck /health"| WEB02
    WEB01 --> SHARE
    WEB02 --> SHARE
    WEB01 --> APP
    WEB02 --> APP

    style LB fill:#e65100,color:#fff
    style WEB01 fill:#1565c0,color:#fff
    style WEB02 fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**The deployment that took the site down for 8 minutes:** A team deployed a new version by stopping IIS on both farm nodes simultaneously, running robocopy, then starting both. During the 8 minutes of deployment, the site returned 503 (HAProxy had no healthy servers). The fix: rolling deployment using HAProxy's admin socket. Drain one server, deploy, re-enable, then repeat for the other.

**The sticky-session surprise:** Brewbase's ordering API was stateful: each server stored the active shopping basket in memory. When `web01` was rebooted, all sessions routed to `web01` were lost. Customers lost their baskets. The fix: migrate to Redis-backed sessions so any server can serve any request; remove cookie-based stickiness from HAProxy.

**The IIS Shared Configuration lock file:** A farm node was rebooted mid-configuration change. The configuration share had a lock file (`applicationHost.config.lck`) left behind; every other farm node failed to reload its configuration. IIS returned 500 on all requests on those nodes. Fix: delete the lock file from the share manually; configure NTFS ACLs on the share to prevent IIS from acquiring an exclusive write lock (use `ReadOnly` shared config mode if supported).

## 7. Technical demonstration

```powershell
# Verify IIS Shared Configuration status on both farm nodes
Invoke-Command -ComputerName brew-web01, brew-web02 -ScriptBlock {
    $cfg = Get-WebConfigurationProperty -PSPath "IIS:" `
        -Filter "/system.webServer" -Name "." 2>$null
    [PSCustomObject]@{
        Server     = $env:COMPUTERNAME
        SitesCount = (Get-Website).Count
        AppPools   = (Get-WebConfiguration "system.applicationHost/applicationPools/add").Count
    }
}

# Check HAProxy stats
curl -s http://brew-proxy01:8404/haproxy-stats | grep -E "web-servers|Status"

# View current server state
echo "show servers state web-servers" | socat stdio /run/haproxy/admin.sock
```

## 8. Hands-on lab

**Lab C24-LAB12: Build the Brewbase web farm**

Deploy two IIS servers with shared configuration, an HAProxy load balancer, and a simple ASP.NET health check endpoint. Perform a rolling deployment of a new application version without downtime.

**Success criteria:**
- `curl -s http://brew-proxy01/health` returns `200` from both servers in alternating order (round-robin visible in HAProxy logs)
- Rolling deployment of a new index.html (changing `v1` to `v2`) completes with zero 503 responses (verified by `ab -n 1000 -c 10 http://brew-proxy01/` running during deployment)
- HAProxy stats page at `http://brew-proxy01:8404/haproxy-stats` shows both servers `UP`

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| AES key not copied to new farm node | New node cannot decrypt shared config; IIS fails to start | Copy key file securely before enabling shared config on the new node |
| Health check endpoint requires authentication | HAProxy health checks return 401; servers incorrectly marked DOWN | Allow anonymous access on the health check URL only |
| Deploying to all servers simultaneously | Complete site outage during deployment | Always use rolling deployment with admin socket to drain one server before deploying |
| Session state not externalised | Server restart causes session loss for all sticky-session clients | Migrate to Redis or SQL Server session state; remove sticky sessions from HAProxy |

## 10. Best practices

1. **Use HAProxy runtime API for deployments, not config reloads** — `disable server` / `enable server` via the admin socket has zero service impact; a full `haproxy -sf $(cat /var/run/haproxy.pid)` reload causes a brief connection reset for in-flight requests.
2. **Health check endpoint should validate the full application stack** — a health check that returns 200 when the database is unreachable sends traffic to a broken server; include a lightweight DB ping.
3. **Monitor HAProxy with Prometheus exporter** — the stats page is human-readable; for alerting, install `haproxy_exporter` and scrape `/metrics`.
4. **Keep IIS Shared Config on a highly available share** — if the config share is unavailable, IIS cannot reload config (new processes fail); use DFS-N for the share path pointing to a replicated target.
5. **Store application content separately from shared config** — shared config covers site bindings and pool settings, not content; content goes in a CI/CD-deployed path or DFS-R-replicated folder.

## 11. Knowledge check

1. IIS Shared Configuration stores its configuration on a network share and encrypts sensitive values. The AES encryption key must be:
   a) Stored on the network share alongside the configuration files
   b) Stored locally on each farm node (copied securely); if the AES key file is not present on a node, IIS cannot decrypt sensitive values and fails to load the shared configuration; the key is a local file so it is not at risk of being read by anyone who only has access to the config share
   c) Generated automatically on each farm node
   d) Stored in Active Directory as a group policy object

2. HAProxy `fall 3` and `rise 2` in a backend server definition mean:
   a) The server must receive 3 requests before it is considered live
   b) After 3 consecutive failed health checks, HAProxy marks the server DOWN and stops sending traffic; after 2 consecutive successful health checks, it marks the server UP again and resumes sending traffic; `fall` and `rise` protect against flapping where a briefly unhealthy server would be toggled in and out of rotation on every check
   c) The server receives 3 times as much traffic as other servers
   d) HAProxy retries each request 3 times before returning a 503

3. Cookie-based session affinity (sticky sessions) in HAProxy is a workaround for applications that:
   a) Need faster load balancing than round-robin provides
   b) Store session state in server memory rather than in a shared external store (Redis, SQL Server); sticky sessions ensure the same client always reaches the same server so the in-memory state is accessible; the correct long-term fix is to externalise session state so any server can serve any client
   c) Require SSL termination at the load balancer
   d) Run on Windows Server only

4. Zero-downtime rolling deployment with HAProxy uses:
   a) A maintenance page shown to users during deployment
   b) The HAProxy admin socket (`/run/haproxy/admin.sock`) to disable one server (`disable server backend/server01`), wait for active sessions to drain, deploy the new version to that server, verify its health endpoint, then re-enable it (`enable server backend/server01`) before repeating for the next server; this means at least one server is always serving traffic throughout the deployment
   c) DNS TTL manipulation to route traffic to only one server
   d) HAProxy config file reload (`haproxy -sf`) which has zero connection impact

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a Bash script that automates the rolling deployment process: given a backend name and a deployment command (passed as arguments), the script should iterate over all servers in the backend, disable each server via the admin socket, wait until its connection count drops to zero (poll `show servers state`), run the deployment command against that server, check the health endpoint, re-enable the server, and move to the next. Include error handling: if the health check fails after deployment, do not re-enable the server and alert.
2. Research IIS Application Request Routing (ARR) as an alternative to HAProxy for Windows-native load balancing. Compare ARR to HAProxy on: platform (Windows-only vs cross-platform), configuration model (IIS GUI vs text file), performance, URL rewriting capabilities, and operational complexity. When would you choose ARR over HAProxy for a Brewbase deployment?
3. The Brewbase ordering application currently stores shopping baskets in ASP.NET InProc session state. Design a migration plan to move session state to Redis (using the `StackExchange.Redis` session provider). Include: Redis cluster setup (3-node Redis Cluster or Redis Sentinel?), code changes required (NuGet package, Web.config), rollout strategy, and how you would validate that sessions survive an IIS worker process recycle.

## 13. Lesson summary

IIS Shared Configuration exports `applicationHost.config` to a network share encrypted with an AES key stored locally on each node; all farm nodes read from the same config, so a change on one is reflected everywhere. HAProxy distributes requests across farm nodes with round-robin or least-connection balancing, health checks (HTTP `/health` endpoint), and ACL-based routing to separate backends for API and static content. Session affinity via cookie insertion routes returning clients to the same server; the long-term solution is external session state. Rolling deployments using the HAProxy admin socket disable and re-enable servers one at a time, ensuring traffic always has at least one healthy server.

## 14. Further learning

- [HAProxy configuration manual](https://www.haproxy.org/download/2.8/doc/configuration.txt)
- [IIS Shared Configuration documentation](https://learn.microsoft.com/en-us/iis/manage/managing-your-configuration-settings/shared-configuration_264)
- [HAProxy runtime API](https://www.haproxy.com/documentation/haproxy/management/#using-the-haproxy-runtime-api)
- [Redis session state for ASP.NET](https://learn.microsoft.com/en-us/azure/azure-cache-for-redis/cache-aspnet-session-state-provider)
