# C01-L12 Knowledge check: answers

1. **b) `server = ThreadingHTTPServer((HOST, PORT), Handler)`.** Creating the server object creates the socket, binds it to the address and port and starts listening, all in that one line; that is why `Address already in use` is raised there. (a) only reads a setting into a variable; (c) runs the accept-and-handle loop on a socket that is already bound; (d) writes the status line of one response.

2. **c) curl in the VM using `127.0.0.1`.** A server bound to loopback accepts only connections addressed to `127.0.0.1` from the same machine. (a) and (b) arrive on the VM's network card address (VirtualBox delivers forwarded connections to the guest's NAT address, `10.0.2.15` by default), and (d) cannot reach the VM at all with NAT networking, let alone its loopback.

3. **`127.0.0.1` is one specific address that always means "this machine"; `0.0.0.0` is a wildcard meaning "all of my IPv4 addresses".** A server bound to `127.0.0.1` can only be reached by programs on the same machine; one bound to `0.0.0.0` can be reached through any of the machine's addresses (loopback, the network card...). You can browse to `127.0.0.1` because it is a real address (on your own machine), but `0.0.0.0` is not the address of any machine: it is only meaningful when *binding*, to say "every address". Clients connect to a real address such as `127.0.0.1` or `10.0.2.15`.

4. **Two additions, following the `/menu` pattern:**
   - Data, near the other data (for example below `ORDERS = []`):
     ```python
     ABOUT = {"name": "brewbase-mini", "version": 1}
     ```
   - A route inside `do_GET`, among the other `elif` branches and before the final `else` (indented like them):
     ```python
             elif self.path == "/about":
                 self.respond(200, ABOUT)
     ```
   Writing the dictionary directly inside `self.respond(...)` is also correct. A branch placed *after* the `else`, or in `do_POST`, would not work.

5. **`ss -ltn` (or `ss -ltn | grep 8080`).** `-l` listening sockets only, `-t` TCP, `-n` numeric ports. The **Local Address:Port** column tells you the bind address: `127.0.0.1:8080` means connections only from inside the VM; `0.0.0.0:8080` (or `*:8080`) means all addresses. Adding `-p` also shows the owning process and PID.

6. **Steps:**
   1. Read the error: the port is held by another process; your new copy never started.
   2. `ss -ltnp | grep 8080` to find the PID that owns the port.
   3. `ps -fp <PID>` to see what it is: usually an older copy of brewbase-mini still running in another terminal (or in the background), sometimes a different program.
   4. Stop it: Ctrl+C in its terminal, or `kill <PID>`. If it is something you must keep, run brewbase-mini on another port instead (`BREWBASE_PORT=8081`).
   5. Start your edited server again and confirm it prints `listening`, then test with `curl` or the client.

7. **Most likely brewbase-mini is bound to `127.0.0.1` only** (for example started with `BREWBASE_HOST=127.0.0.1`). Loopback works inside the VM, but the forwarded connection arrives on the VM's network card address, where nothing listens, so the guest refuses and VirtualBox can only reset the browser's connection. Confirm with **`ss -ltn | grep 8080`**: it shows `127.0.0.1:8080` instead of `0.0.0.0:8080`. (Listening on a different port than the rule's guest port gives the same browser symptom; the same command shows that too.)

8. **Orders would seem to appear and disappear.** Each copy keeps its own `ORDERS` list in its own memory. The load balancer sends each request to either copy, so an order placed through one copy is missing when `GET /orders` lands on the other; order ids are duplicated too (both copies start at 1). Restarting either copy also loses its orders. Running several copies only works when they are stateless and share their data through a database (C01-L14, C01-L15), which is exactly what v2 starts doing in C01-L18.
