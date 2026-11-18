# L20 Knowledge Check — Answers

## Question 1
**Correct answer: B**
In HAProxy, a frontend is what clients connect to — it defines the bind address, port and listening mode. A backend is the pool of servers that traffic is forwarded to, with the balancing algorithm and health checks. They are always separate blocks (or combined in a `listen` block for simple TCP proxies).

## Question 2
**Correct answer: C**
ACLs with `path_beg` match the URL path and `use_backend` directs traffic to the named backend when the ACL matches. `option forwardfor` adds client IP headers. `balance source` is a balancing algorithm, not a routing mechanism. `option httpchk` is for health checks.

## Question 3
**Correct answer: B**
`mode tcp` is for protocols where HAProxy should not parse or modify the data stream — just forward bytes. PostgreSQL, MySQL, MongoDB, Redis and other binary protocols use this mode. HTTP parsing (`mode http`) only makes sense for HTTP traffic.

## Question 4
**Correct answer: C**
HAProxy does not remove a server on the first failed check — this would cause flapping if a server is briefly busy. The `fall` parameter (default 3) means three consecutive failed checks are needed before a server is marked DOWN. After marking DOWN, it continues checking; when `rise` consecutive successes (default 2) occur, it goes back UP.

## Question 5
**Correct answer: B**
`option forwardfor` tells HAProxy to add an `X-Forwarded-For` HTTP header containing the original client's IP address. Without this, backends see the load balancer's IP as the source of all requests and cannot log real client IPs or implement IP-based rate limiting.

## Question 6
**Correct answer: C**
`systemctl reload haproxy` sends SIGUSR2 to the HAProxy master process, which spawns a new worker with the new configuration and smoothly drains connections from the old worker. Existing connections are not dropped. `restart` creates a completely new process, dropping all connections.

## Question 7
**Correct answer: D**
When the stats page shows a backend DOWN, the most likely cause is that the health check is failing. This means either the check path returns non-200, the backend port is unreachable from HAProxy (firewall), or the backend process is listening on a different port than configured. The process running does not guarantee it is accessible from HAProxy's network path.

## Question 8
**Correct answer: C**
`rise` is the recovery threshold: after a server goes DOWN, it must pass `rise` consecutive health checks before HAProxy puts it back in the rotation as UP. Without this, a flapping server (failing, then briefly passing, then failing) would constantly enter and exit the pool.
