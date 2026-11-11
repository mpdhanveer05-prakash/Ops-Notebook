---
id: C01-L12
course: C01
module: C01-M4
title: Build a tiny client-server application
level: beginner
type: hands-on
estimated_minutes: 150
prerequisites: [C01-L11]
environment: local-vm
cost: "Free"
tools: ["The Ubuntu 24.04 Desktop VM from C01-L05", "Python 3.12 (preinstalled on Ubuntu 24.04)", "curl 8.5 (installed in C01-L11)", "ss from iproute2 (preinstalled)", "Your hypervisor's network settings: VirtualBox 7.x, Hyper-V or UTM", "A web browser on the host"]
diagrams: [C01-D10]
labs: [C01-LAB12]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Build a tiny client-server application

## 1. Lesson introduction

In C01-L11 you sent requests to brewbase-mini without looking inside it. Now you open it up. It is about fifty lines of Python, and those lines contain everything every web service does, from a hobby project to the Brewbase orders API: claim a network port, wait, read a request, decide which code should handle it, send back a status, headers and a body, and wait again.

Knowing that skeleton pays off the first time a service "works on my machine" but not from anywhere else. These are some of the most common tickets an infrastructure engineer sees:

- "The app starts fine, but nobody else can reach it." (Often it is listening on the wrong address: section 4.2.)
- "After the deploy, the new version crashes with *Address already in use*." (The old copy never stopped: section 4.3.)
- "Customers' orders vanished when we restarted the server." (They only ever lived in memory: section 4.6.)

**The problem this lesson solves:** a service is not just code; it is code *listening at an address and port*, reachable (or not) through layers of networking you control. In this lesson you run the server and its client in your VM, extend the server with a new endpoint, reach it from your host computer's browser through the hypervisor, and then diagnose three realistic faults from their error messages alone.

## 2. Prerequisites

- You can send GET and POST requests with curl and read status codes and JSON (C01-L11).
- You know what a process is and how to stop one with Ctrl+C (C01-L08), and that a service waits for connections on a port (C01-L09).
- You know what an environment variable is in outline (C01-L09).
- Your Ubuntu 24.04 Desktop VM boots and has a NAT network adapter (C01-L05), and you know how to open its settings in your hypervisor (C01-L06).
- You have copied the course `labs` folder into the VM as `~/c01-labs` (C01-LAB11).

**Self-check:**
1. In C01-L11, what did curl print when you sent a request to a port where nothing was listening?
2. Why can two programs not both be "the server on port 8080" at the same time? Guess; section 4.3 confirms.
3. Your VM has its own IP address. Can your host computer reach it directly? Write down what you think; section 4.8 explains why the answer depends on the hypervisor.

## 3. Learning objectives

After this lesson you will be able to:

1. **Run** the provided brewbase-mini server and **explain** which part of its code listens, which part routes and which part responds.
2. **Extend** the server with a new endpoint by following an existing pattern, and test it.
3. **Reach** the server from a second terminal with the provided client script, and from the host computer through VM port forwarding or the VM's own address.
4. **Diagnose** "connection refused", "address already in use" and "unreachable from the host" failures from their error messages and from `ss -ltn`.
5. **Explain** why data kept in a server's memory disappears on restart, and what keeping it in a database changes.

## 4. Conceptual explanation

### 4.1 What a server program does

A **server** is an ordinary program with one unusual habit: instead of doing a job and exiting, it waits for other programs to contact it. The operating system provides the tools. In order, a server:

1. **Creates a socket.** A **socket** is the operating system's object for one end of a network conversation, like a file handle but for network traffic.
2. **Binds** the socket to an **address and port**, for example `0.0.0.0:8080`. Binding says "send connections for this address and port to me".
3. **Listens**: tells the operating system to start queuing incoming connections.
4. **Accepts** a connection when a client arrives, reads the request, works out the answer, writes the response.
5. Goes back to step 4, forever, until it is stopped.

A **client** does the mirror image: it creates a socket, **connects** to the server's address and port, writes a request and reads the response. The **listening socket** is what makes a program a server. You will see listening sockets directly with the `ss` command in section 4.9.

Python's standard library hides steps 1-5 inside two classes from the `http.server` module:

- `ThreadingHTTPServer` creates the socket, binds, listens and accepts. "Threading" means each connection is handled in its own thread (C01-L08), so one slow client does not block the others.
- `BaseHTTPRequestHandler` reads and parses each HTTP request, then calls a method named after the HTTP method: `do_GET` for GET, `do_POST` for POST. Your code fills in those methods.

### 4.2 Which address to listen on: 127.0.0.1 or 0.0.0.0

A computer usually has several IP addresses at once: in your VM, at least the **loopback** address `127.0.0.1` (which always means "this machine") and the address of its virtual network card, such as `10.0.2.15` with VirtualBox NAT. When a server binds, it chooses which of those addresses it will accept connections on:

| Bind address | Who can connect | When it is used |
|---|---|---|
| `127.0.0.1` (loopback) | Only programs on the same machine | Development, admin tools, databases that only local apps should reach |
| `0.0.0.0` ("all IPv4 addresses") | Anyone who can reach any of the machine's addresses, subject to firewalls | Services meant to be used from other machines, including from the host |
| One specific address, such as `10.0.2.15` | Only connections arriving on that network card | Machines with several networks that should expose a service on one |

`0.0.0.0` is not an address you connect *to*; it is a wildcard meaning "every address I have". The IPv6 equivalents are `::1` (loopback) and `::` (all), which C04 covers.

Binding to `127.0.0.1` is the safe default for anything unfinished, and a classic cause of "it works for me but nobody else can reach it": requests from inside the machine succeed, requests from outside are refused. brewbase-mini reads its bind address from the environment variable `BREWBASE_HOST` and defaults to `0.0.0.0`, because the lab needs it reachable from the host.

### 4.3 Ports: one listener per address and port

A **port** is a number from 1 to 65535 that lets one machine run many network services at once. Each listening socket owns one port on its address; the operating system delivers each incoming connection to the program that owns that port. Some numbers are conventional: 22 (SSH), 80 (HTTP), 443 (HTTPS), 5432 (PostgreSQL). Development servers often use 8000 or 8080.

Two rules matter now:

- **Only one program can listen on a given address and port.** If a second program tries to bind `0.0.0.0:8080` while the first still holds it, the operating system refuses with `OSError: [Errno 98] Address already in use`. The usual culprit is an older copy of the same program you forgot to stop. Because `0.0.0.0` covers every address, it also clashes with a listener on `127.0.0.1:8080`.
- **Ports below 1024 are privileged on Linux.** An ordinary user binding port 80 gets `PermissionError: [Errno 13] Permission denied`. Real web servers start with administrator rights or are placed behind one that has them (C04, C12).

### 4.4 Routing: which code answers which request

**Routing** is the decision "this request goes to that piece of code". In brewbase-mini, the HTTP method chooses the Python method (`do_GET` or `do_POST`), and inside it a chain of `if`/`elif` compares the request **path** with each known path. The first match runs; anything that matches nothing falls through to the last branch, which answers 404.

That is the whole idea behind the routing in every web framework you will meet (Flask in C05, Express in the Brewbase orders API): a table of *method + path → handler*. Frameworks add conveniences such as path parameters (`/orders/{id}`) but the decision is the same.

The **pattern** you will follow to add an endpoint has two parts: data or code that produces the answer, and one routing branch that connects a path to it. Adding `GET /hours` means copying the `/menu` branch and changing two words.

### 4.5 Responding: status, headers, body

Every response brewbase-mini sends goes through one helper method, `respond()`, so all responses have the same shape:

1. `send_response(status)` writes the status line, for example `HTTP/1.0 201 Created`, plus the standard `Server` and `Date` headers.
2. `send_header("Content-Type", "application/json")` tells the client the body is JSON.
3. `send_header("Content-Length", ...)` gives the body size in **bytes**. The text is first encoded to bytes with UTF-8 (C01-L01), because the network carries bytes, not characters.
4. `end_headers()` writes the blank line that ends the headers.
5. `wfile.write(data)` sends the body. `wfile` is the connection, treated like a file you can write to.

Putting all responses through one helper is a habit worth copying: when you later need a new header on every response (a request id, a security header), you change one place.

### 4.6 Where the data lives: memory or a database

brewbase-mini keeps orders in a Python list called `ORDERS`. That list exists only in the **memory** of the running process. Consequences:

- **Restart the server and every order is gone.** Memory is released when a process ends (C01-L01, C01-L08).
- **Two copies do not share data.** If you ran a second copy on another port, each would have its own separate list.
- **A crash loses everything since start-up.**

That is acceptable for a menu, which is written in the code, and unacceptable for orders. Real services keep data that must survive in a **database**: a separate program (or file) designed to store data safely on disk and share it between many clients. Module C01-M5 starts with exactly that problem: C01-L14 stores the Brewbase menu and orders in SQLite, and C01-L15 moves them to a PostgreSQL server. In C01-L18, brewbase-mini v2 reads its menu from a database file.

A server that keeps nothing important in its own memory between requests is called **stateless** (C01-L10). Stateless services can be restarted, replaced and run in many copies freely, which is why modern deployment tools (containers in C12, Kubernetes in C15) assume them.

### 4.7 The client side

The provided client, `brewbase_client.py`, is the other half of the conversation. It builds a request with Python's `urllib.request`, sends it, and turns the result into readable text. It is worth reading because it shows that a "client" is just a program that knows the server's address and contract:

- The server address comes from the environment variable `BREWBASE_URL` (default `http://127.0.0.1:8080`). Clients should never hard-code where a service lives; the same client then works against your VM, a test server or production.
- It sets a **timeout** of 5 seconds, so a missing server produces an error instead of a hang (C01-L11, best practices).
- It separates two kinds of failure, which is exactly the distinction you need when troubleshooting:
  - **The server answered with an error** (`HTTPError`): there is a status code, such as 400, and a body to read.
  - **No HTTP answer at all** (`OSError`): connection refused, timed out or reset. The problem is below the application: the process, the port or the network.
- If the reply is not JSON, it says so and asks "Is this really brewbase-mini?" Something else answering on the expected port is a real-world failure you will meet in the lab.

### 4.8 Crossing the VM boundary

Your VM sits behind the hypervisor's virtual network (C01-L04, C01-L05). With the default **NAT** (Network Address Translation) mode, the VM can reach out to the internet, but nothing outside can open a connection *in* to it, much like a home router protects the computers behind it. To let your host computer's browser reach brewbase-mini you need one of these:

| Your setup | How the host reaches the VM | What you do |
|---|---|---|
| VirtualBox, NAT adapter (the C01 default) | **Port forwarding**: VirtualBox listens on a host port and passes each connection to a guest port | Add a rule: host IP `127.0.0.1`, host port `8080`, guest port `8080`. Browse `http://127.0.0.1:8080/menu` on the host |
| VirtualBox, extra **host-only** adapter | The VM gets an address on a private network shared only with the host (typically `192.168.56.x`) | Browse `http://<VM host-only IP>:8080/menu` |
| Hyper-V, **Default Switch** | The VM gets an address on an internal NAT network that the host can reach directly | Find the VM's IP with `hostname -I` and browse `http://<that IP>:8080/menu` (the address can change after a reboot) |
| UTM, **Shared Network** (default) | The VM gets an address (typically `192.168.64.x`) that the Mac can reach directly | Browse `http://<VM IP>:8080/menu` (port forwarding in UTM exists only in its "Emulated VLAN" mode) |
| Multipass | The instance's IP is reachable from the host | `multipass info <name>` shows the IPv4 address |

**Port forwarding** means: "connections arriving at *this* host address and port should be passed to *that* guest port". With VirtualBox NAT, the guest side is the VM's NAT address (`10.0.2.15` by default). Setting the rule's host IP to `127.0.0.1` keeps the forwarded port private to your own computer instead of exposing it to your whole network.

Whichever path you use, the connection arrives at the VM's **network card**, not at its loopback address. A server bound to `127.0.0.1` therefore never sees it. That is why brewbase-mini must listen on `0.0.0.0` for this lesson.

### 4.9 Is anything listening? A first look with ss

`ss` ("socket statistics") lists the sockets on a Linux machine. Three options make it answer "who is waiting for connections?":

| Option | Meaning |
|---|---|
| `-l` | Only **listening** sockets |
| `-t` | Only **TCP** (HTTP runs on TCP; C04) |
| `-n` | Show port **numbers** (8080), not service names (http-alt) |
| `-p` | Also show the **process** that owns each socket (for other users' processes you need `sudo`) |

The column to read is **Local Address:Port**: `0.0.0.0:8080` means "listening on all IPv4 addresses, port 8080"; `127.0.0.1:8080` means "loopback only". The **Process** column (with `-p`) gives the program name and its **PID** (process id, C01-L08), which you can pass to `ps -fp <PID>` to see its full command line, or to `kill <PID>` to stop it politely. Course C02-L10 and C04 go further; this first look is enough to answer the three questions behind most "can't connect" tickets: *is it listening, on which address, and which process is it?*

### 4.10 Three failures and the errors they produce

Most "I can't reach the service" problems come down to a small set of causes, and each produces a recognisable error. Learn to read the error first:

| Failure | What you see | Where | What it proves |
|---|---|---|---|
| Nothing listening on that port (server stopped, crashed, or on another port) | curl: `(7) Failed to connect ... Couldn't connect to server`; client: `[Errno 111] Connection refused` | Inside the VM | The machine was reached and actively refused: wrong port, or no process |
| Port already taken when **starting** the server | `OSError: [Errno 98] Address already in use` | The server's own terminal | Another process holds that address and port; find it with `ss -ltnp` |
| Server bound to `127.0.0.1`, or no forwarding rule, or wrong host port | Host browser: "connection was reset", "empty response" or "unable to connect"; inside the VM everything works | Host only | The service is fine; the path from outside is not |
| Wrong IP address, VM network down, firewall dropping traffic | Waits, then `(28) ... timed out` | Anywhere | Packets are not getting an answer at all; a network problem |
| Something else answers on the port | A status code, but HTML instead of JSON, or an unexpected `Server` header | Anywhere | You are talking to the wrong program |

Why "reset" and not "refused" through VirtualBox NAT? VirtualBox itself listens on the host port and accepts the browser's connection, then tries to connect to the guest. When the guest refuses, VirtualBox can only close the connection it already accepted, so the browser reports a reset or an empty response. With Hyper-V or UTM, the browser connects to the guest directly and sees a plain refusal.

The habit to build: **test from the inside out.** First from inside the VM with `127.0.0.1`, then inside the VM with the VM's own IP address, then from the host. The first test that fails tells you which layer is broken. C01-L18 turns this into a full method.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Socket | Operating-system object for one end of a network conversation | A port (the number a socket is bound to) |
| Bind | Claim an address and port for a listening socket | Connect (what a client does) |
| Listening socket | A socket waiting for incoming connections; what makes a program a server | An established connection to one client |
| Loopback, `127.0.0.1` | Address meaning "this same machine"; unreachable from outside | `0.0.0.0` |
| `0.0.0.0` (when binding) | Wildcard for "all my IPv4 addresses" | An address you can browse to |
| Route / handler | Code chosen to answer a given method and path | A network route (C04: how packets find their way) |
| Port forwarding | A rule passing connections from a host port to a guest port | Opening a firewall port |
| NAT (VM networking) | Hypervisor mode where the VM shares the host's connection outwards but is not reachable inwards | Host-only or bridged networking |
| In-memory state | Data held only by a running process; lost on restart | Data in a database or file on disk |
| `ss -ltn` | Lists listening TCP sockets with numeric ports | `ping` (tests reachability, not services) |

## 5. Architecture and working principles

### 5.1 The whole picture

```mermaid
%% C01-D10 brewbase-mini client and server across the VM boundary
flowchart LR
    subgraph HOST["Host computer: Windows, macOS or Linux"]
      BR["Web browser<br/>http://127.0.0.1:8080/menu"]
      FWD["Hypervisor NAT port forwarding<br/>rule: host 127.0.0.1:8080<br/>to guest port 8080"]
      BR -->|"1 connect to host port 8080"| FWD
    end

    subgraph VM["Ubuntu 24.04 VM"]
      NIC["Virtual network card<br/>for example 10.0.2.15"]
      LO["Loopback 127.0.0.1<br/>reachable only inside the VM"]
      SRV["brewbase-mini (python3)<br/>LISTEN 0.0.0.0:8080<br/>ROUTE /healthz /menu /orders /hours<br/>RESPOND status + headers + JSON"]
      MEM[("ORDERS list<br/>in memory only")]
      CLI["brewbase_client.py or curl<br/>in a second terminal"]
      NIC -->|"3 delivered to the listening socket"| SRV
      CLI -->|"a request to 127.0.0.1:8080"| LO
      LO -->|"b same listening socket"| SRV
      SRV --- MEM
    end

    FWD -->|"2 through the virtual network"| NIC
    BR -.->|"Hyper-V, UTM or host-only: browse the VM's own IP"| NIC
```

*Figure C01-D10: brewbase-mini reached from inside the VM through loopback, and from the host through the hypervisor.*

1. The host's browser connects to `127.0.0.1:8080` on the **host**. With VirtualBox NAT, VirtualBox owns that host port because of the forwarding rule.
2. VirtualBox passes the connection through the virtual network to the VM's network card (`10.0.2.15` by default).
3. Ubuntu delivers it to the socket listening on port 8080. Because brewbase-mini bound `0.0.0.0`, that includes the network card's address.
   (Dashed line) With Hyper-V, UTM or a host-only adapter, there is no forwarding rule: the browser connects straight to the VM's own IP address and joins at step 3.
- a, b. Inside the VM, the client script or curl connects to `127.0.0.1:8080`; the loopback address leads to the same listening socket. This path works even when the outside paths do not, which is why it is the first thing to test.
- The server keeps orders in a list in its own memory; nothing is written to disk.

*Alt text: The host computer's browser requests 127.0.0.1:8080; the hypervisor's port-forwarding rule passes the connection through the virtual network to the Ubuntu VM's network card, where brewbase-mini listens on all addresses at port 8080. Inside the VM, the client script reaches the same server through the loopback address. With Hyper-V, UTM or a host-only network, the browser uses the VM's own IP address instead of a forwarding rule. Orders are kept only in the server's memory.*

### 5.2 Inside brewbase-mini

This is the complete server, `labs/_shared/brewbase-mini/v1/brewbase_mini.py`. It is the single course copy, also used as a black box in C01-L11 and as the base of v2 in C01-L18. Read it once top to bottom, then use the walkthrough below.

```python
#!/usr/bin/env python3
"""brewbase-mini v1: a tiny taste of the Brewbase orders API (course C01, lessons L11, L12).
Python 3 standard library only. Orders live in memory and are lost when the server stops."""
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HOST = os.environ.get("BREWBASE_HOST", "0.0.0.0")    # which address to listen on
PORT = int(os.environ.get("BREWBASE_PORT", "8080"))  # which port to listen on

MENU = [
    {"id": 1, "name": "Espresso", "price_cents": 220},
    {"id": 2, "name": "Flat white", "price_cents": 310},
    {"id": 3, "name": "Chai latte", "price_cents": 340},
]
ORDERS = []


class Handler(BaseHTTPRequestHandler):
    def respond(self, status, body, headers=None):  # RESPOND: status line, headers, JSON body
        data = json.dumps(body).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        for name, value in (headers or {}).items():
            self.send_header(name, value)
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):  # ROUTE: one branch per path
        if self.path == "/healthz":
            self.respond(200, {"status": "ok"})
        elif self.path == "/menu":
            self.respond(200, MENU)
        elif self.path == "/orders":
            self.respond(200, ORDERS)
        else:
            self.respond(404, {"error": "no such path", "path": self.path})

    def do_POST(self):
        if self.path in ("/healthz", "/menu"):
            return self.respond(405, {"error": "this path only accepts GET"}, {"Allow": "GET"})
        if self.path != "/orders":
            return self.respond(404, {"error": "no such path", "path": self.path})
        try:
            size = int(self.headers.get("Content-Length", 0))
            item_id = json.loads(self.rfile.read(size))["item_id"]
            item = next(i for i in MENU if i["id"] == item_id)
        except (ValueError, KeyError, TypeError, StopIteration):
            return self.respond(400, {"error": 'send JSON like {"item_id": 1} with an id from /menu'})
        order = {"id": len(ORDERS) + 1, "item": item["name"], "status": "PENDING"}
        ORDERS.append(order)
        self.respond(201, order)


if __name__ == "__main__":
    server = ThreadingHTTPServer((HOST, PORT), Handler)  # LISTEN: claim the address and port
    print(f"brewbase-mini listening on http://{HOST}:{PORT}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nbrewbase-mini stopped")
```

**Walkthrough, in the order things happen:**

- **Configuration (lines 8-9).** `os.environ.get("BREWBASE_HOST", "0.0.0.0")` reads an environment variable, with a default if it is not set. The port arrives as text, so `int(...)` converts it to a number. Reading settings from the environment instead of editing code is a widely used convention (see the Twelve-Factor App in Further learning).
- **Data (lines 11-16).** `MENU` is a list of dictionaries, Python's equivalent of a JSON array of objects. `ORDERS` starts empty: this is the in-memory state from section 4.6.
- **LISTEN (line 57).** `ThreadingHTTPServer((HOST, PORT), Handler)` creates the socket, binds it and starts listening, all at once. If the port is taken, *this* line raises `Address already in use`, before the "listening" message is printed. Then `serve_forever()` loops: accept, handle, repeat. Ctrl+C raises `KeyboardInterrupt`, which the `except` turns into a tidy message instead of an error.
- **ROUTE (lines 30-38 and 40-43).** For each request, the framework calls `do_GET` or `do_POST` on a fresh `Handler`, with `self.path` holding the path. The `if`/`elif` chain is the routing table. POST to `/healthz` or `/menu` gets 405 with an `Allow` header; any other unknown path gets 404. Methods with no `do_...` method at all (PUT, DELETE) are answered 501 by the framework itself, as you saw in C01-L11.
- **Handling an order (lines 44-52).** The `Content-Length` header says how many bytes of body to read from `self.rfile`. `json.loads` turns the JSON text into Python data; `next(...)` finds the menu item whose id matches. Anything that goes wrong (not JSON, no `item_id`, not an object, no such item) raises one of the four exceptions listed, and the server answers 400 instead of crashing. On success it builds the order, appends it to `ORDERS` and answers **201**.
- **RESPOND (lines 20-28).** The `respond` helper from section 4.5. The optional `headers` argument lets the 405 branch add `Allow: GET`.
- **Logging.** You did not write any, yet each request prints a line in the server's terminal. `BaseHTTPRequestHandler` logs every request to standard error: client address, time, request line and status code.

The client is built the same way in about 50 lines; its key function is `call()`:

```python
def call(method, path, body=None):
    """Send one HTTP request; return (status code, decoded JSON reply)."""
    data = json.dumps(body).encode("utf-8") if body is not None else None
    request = urllib.request.Request(BASE_URL + path, data=data, method=method,
                                     headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=5) as response:
            status, raw = response.status, response.read()
    except urllib.error.HTTPError as err:  # the server answered with a 4xx or 5xx code
        status, raw = err.code, err.read()
    except OSError as err:                 # no HTTP answer at all (refused, timed out, reset...)
        sys.exit(f"ERROR cannot reach {BASE_URL}: {getattr(err, 'reason', err)}")
```

The rest of the client (`brewbase_client.py`, in the same folder) checks that the reply is JSON and prints it for the `menu`, `order <id>`, `orders` and `health` commands.

### 5.3 Working principles

- **Every web service is listen, route, respond.** Frameworks, containers and cloud platforms add layers around this loop; they do not replace it.
- **Configuration decides reachability.** The same code is reachable from everywhere or from nowhere depending on one setting, the bind address. Check settings before suspecting code.
- **Errors carry location.** A status code means the application answered; refused means no listener; reset through NAT means the forwarder could not reach a listener; a timeout means the network.
- **Memory is temporary.** Anything that must survive a restart belongs in a database or file, not in a variable.

## 6. Real-world engineering examples

**"Works on my laptop, not in the container."** A developer packages a small API into a container (C12). It answers on their laptop with `curl 127.0.0.1:5000` before packaging, but inside the container it is unreachable from outside. The framework's development server binds `127.0.0.1` by default, which inside a container means "only this container". Changing the bind address to `0.0.0.0` fixes it. This is one of the most frequently asked container questions, and it is exactly the brewbase-mini fault you will fix in the lab.

**The deploy that could not start.** A team restarts a service by running "start the new version" without first stopping the old one. The new process exits immediately with `Address already in use`; the old version keeps serving traffic, so nobody notices for two days that the "deployed" fix is not live. `ss -ltnp` shows the old PID and its start time. The lasting fix is to let a service manager (systemd, C02-L11) own start and stop, so there is only ever one copy.

**Lost shopping carts.** An online shop keeps carts in server memory. On a busy day a second server is added behind a load balancer; customers' carts start "randomly" emptying, because consecutive requests land on different servers, each with its own memory. Moving carts into a shared store (a database or a cache such as Valkey) makes the servers stateless and the problem disappears.

## 7. Technical demonstration

Everything below runs **inside your Ubuntu 24.04 Desktop VM** unless the heading says "host". Outputs were produced with the course files on Python 3; dates, times, PIDs and your VM's IP address will differ.

**Step 1: get a working copy and start the server (terminal 1).**

```bash
# Ubuntu 24.04, terminal 1
mkdir -p ~/brewbase-mini
cp ~/c01-labs/_shared/brewbase-mini/v1/brewbase_*.py ~/brewbase-mini/
cd ~/brewbase-mini
ls
python3 brewbase_mini.py
```

```text
brewbase_client.py  brewbase_mini.py
brewbase-mini listening on http://0.0.0.0:8080
```

The cursor stays on the next line: the server is waiting. Leave this terminal visible; it will log each request.

**Step 2: see the listening socket (terminal 2).**

```bash
# Ubuntu 24.04, terminal 2
ss -ltn
```

```text
State  Recv-Q Send-Q Local Address:Port  Peer Address:PortProcess
LISTEN 0      4096   127.0.0.53%lo:53         0.0.0.0:*
LISTEN 0      4096      127.0.0.54:53         0.0.0.0:*
LISTEN 0      4096       127.0.0.1:631        0.0.0.0:*
LISTEN 0      5            0.0.0.0:8080       0.0.0.0:*
LISTEN 0      4096           [::1]:631           [::]:*
```

Your list will contain other lines (port 53 belongs to Ubuntu's local DNS resolver, 631 to the printing service). Find yours: `0.0.0.0:8080`, listening on all addresses. `Send-Q` 5 is the length of the queue of not-yet-accepted connections that Python asked for. Add `-p` to see the owner: `ss -ltnp | grep 8080` shows `users:(("python3",pid=...,fd=3))`.

**Step 3: use the client and curl (terminal 2).**

```bash
# Ubuntu 24.04, terminal 2
cd ~/brewbase-mini
python3 brewbase_client.py menu
python3 brewbase_client.py order 2
python3 brewbase_client.py order 9
python3 brewbase_client.py orders
curl -s http://127.0.0.1:8080/healthz; echo
```

```text
HTTP 200
  1  Espresso            2.20
  2  Flat white          3.10
  3  Chai latte          3.40
HTTP 201  order #1: Flat white (PENDING)
HTTP 400  {"error": "send JSON like {\"item_id\": 1} with an id from /menu"}
HTTP 200  1 order(s)
  #1 Flat white (PENDING)
{"status": "ok"}
```

(`; echo` adds the newline that the JSON body does not end with.) Terminal 1 has logged one line per request, for example:

```text
127.0.0.1 - - [12/Nov/2026 09:31:07] "GET /menu HTTP/1.1" 200 -
127.0.0.1 - - [12/Nov/2026 09:31:08] "POST /orders HTTP/1.1" 201 -
127.0.0.1 - - [12/Nov/2026 09:31:08] "POST /orders HTTP/1.1" 400 -
```

**Step 4: memory is temporary.** In terminal 1 press **Ctrl+C**, then start the server again with `python3 brewbase_mini.py`. In terminal 2:

```bash
# Ubuntu 24.04, terminal 2
python3 brewbase_client.py orders
```

```text
HTTP 200  0 order(s)
```

Terminal 1 showed `^C` and `brewbase-mini stopped` before the restart. The order from step 3 is gone: it lived only in the old process's memory.

**Step 5: extend the server with `GET /hours`.** Stop the server (Ctrl+C) and open the file in the Text Editor: `gedit ~/brewbase-mini/brewbase_mini.py &`. Make two additions by following the `/menu` pattern.

Below the line `ORDERS = []`, add the data:

```python
HOURS = {"Mon-Fri": "07:00-18:00", "Sat-Sun": "08:00-16:00"}
```

In `do_GET`, directly below the two lines of the `/menu` branch, add a route. Indentation must line up exactly with the `elif` above it (8 spaces, then 12):

```python
        elif self.path == "/hours":
            self.respond(200, HOURS)
```

Save, restart the server in terminal 1, and test in terminal 2:

```bash
# Ubuntu 24.04, terminal 2
curl -i http://127.0.0.1:8080/hours
```

```text
HTTP/1.0 200 OK
Server: BaseHTTP/0.6 Python/3.12.3
Date: Thu, 12 Nov 2026 09:40:22 GMT
Content-Type: application/json
Content-Length: 52

{"Mon-Fri": "07:00-18:00", "Sat-Sun": "08:00-16:00"}
```

If the server refuses to start after your edit, read the last line of the error: `IndentationError` means the spaces do not line up; `NameError: name 'HOURS' is not defined` means the data line is missing or misspelt.

**Step 6: produce "address already in use".** Leave the server running in terminal 1 and start a second copy in terminal 2:

```bash
# Ubuntu 24.04, terminal 2
python3 ~/brewbase-mini/brewbase_mini.py
```

```text
Traceback (most recent call last):
  File "/home/you/brewbase-mini/brewbase_mini.py", line 59, in <module>
    server = ThreadingHTTPServer((HOST, PORT), Handler)  # LISTEN: claim the address and port
...
OSError: [Errno 98] Address already in use
```

(Your line number is 59 if you added the three `/hours` lines; 57 without them. The `...` stands for several lines inside Python's own library.) A **traceback** lists the chain of calls that led to an error; the last line is the error itself and the first `File` line is where *your* code was. The second copy never printed "listening", because binding failed. Nothing is wrong with the first copy.

**Step 7: bind to loopback only and test via the VM's own address.** Stop the server in terminal 1 (Ctrl+C) and restart it bound to loopback:

```bash
# Ubuntu 24.04, terminal 1
BREWBASE_HOST=127.0.0.1 python3 ~/brewbase-mini/brewbase_mini.py
```

```text
brewbase-mini listening on http://127.0.0.1:8080
```

In terminal 2, find the VM's own address and use it:

```bash
# Ubuntu 24.04, terminal 2
hostname -I
curl http://127.0.0.1:8080/healthz; echo
curl http://10.0.2.15:8080/healthz
```

```text
10.0.2.15
{"status": "ok"}
curl: (7) Failed to connect to 10.0.2.15 port 8080 after 0 ms: Couldn't connect to server
```

Use the first address that *your* `hostname -I` prints instead of `10.0.2.15` (that one is VirtualBox NAT's default; Hyper-V and UTM give different ranges). The same server answers on loopback and refuses on the network card: exactly what the host would experience. Restart it with plain `python3 ~/brewbase-mini/brewbase_mini.py` (default `0.0.0.0`) and the second curl succeeds.

**Step 8 (host): reach the server from your host computer's browser.** Leave the server running on `0.0.0.0:8080`.

*VirtualBox (NAT):* in VirtualBox Manager, select the VM → **Settings** → **Network** → **Adapter 1** (Attached to: NAT) → **Port Forwarding** (in VirtualBox 7.1 and later, switch the settings window to **Expert** mode if you do not see it) → **+** and fill in: Name `brewbase`, Protocol `TCP`, Host IP `127.0.0.1`, Host Port `8080`, Guest IP empty, Guest Port `8080` → **OK**. The rule takes effect while the VM is running. The same rule from a host terminal (Windows, macOS or Linux), while the VM runs:

```bash
# Host terminal, VirtualBox installed; use your VM's name exactly as VirtualBox shows it
VBoxManage controlvm "<your VM name>" natpf1 "brewbase,tcp,127.0.0.1,8080,,8080"
```

Then browse to `http://127.0.0.1:8080/menu` on the host.

*Hyper-V, UTM or Multipass:* browse to `http://<VM IP>:8080/menu`, using the address from `hostname -I` in the VM.

Expected result in the host browser: the menu JSON. Firefox shows it in a formatted viewer with a "Raw Data" tab; other browsers show the raw text `[{"id": 1, "name": "Espresso", "price_cents": 220}, ...]`. Terminal 1 logs the request with the address it came from: `10.0.2.2` is how VirtualBox NAT presents the host to the guest; with Hyper-V or UTM you see the host's address on the virtual network.

## 8. Hands-on lab

The full lab is in [`../labs/LAB12_Brewbase_Mini_Run_It_Extend_It_Break_It/README.md`](../labs/LAB12_Brewbase_Mini_Run_It_Extend_It_Break_It/README.md). Summary:

- **Objective:** run brewbase-mini, request `/menu` and POST an order with curl and the client script, add a `/hours` endpoint, reach the server from the host browser, then repair a deliberately broken setup.
- **Environment and cost:** your Ubuntu 24.04 Desktop VM and its hypervisor (tier `local-vm`); free; about 75 minutes.
- **You will:** repeat the demonstration as a guided exercise, then run the lab's break script (`setup.sh`). It leaves a forgotten test web server on port 8080, configures brewbase-mini to listen on `127.0.0.1` only, and moves it to port 8081, which your forwarding rule does not cover. Starting only from a ticket ("the menu page shows an error page"), you find and fix all three.
- **Validation:** `check.sh` inside the VM confirms the settings, the endpoints (including `/hours`) and that the server answers on the VM's network address; you confirm the host browser shows the menu and explain each fault in one sentence.

**Browser practice:** this lesson's page offers an in-browser Linux terminal with Python, where you can run brewbase-mini and its client without a VM and practise extending the protocol. The host-browser and port-forwarding steps need your own VM.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `[Errno 111] Connection refused` (client) or `curl: (7)` | Server not running, crashed after your edit, or on another port | Look at the server's terminal; `ss -ltn \| grep 808` shows what listens where |
| `OSError: [Errno 98] Address already in use` | Another copy (or another program) already holds the port | `ss -ltnp \| grep 8080` to get the PID; stop that copy (Ctrl+C in its terminal or `kill <PID>`), then start again |
| `PermissionError: [Errno 13] Permission denied` when binding | Port below 1024 (for example 80) as a normal user | Use a port of 1024 or above, such as 8080 |
| Works with `127.0.0.1` inside the VM, fails with the VM's IP | Server bound to `127.0.0.1` | Unset `BREWBASE_HOST` or set it to `0.0.0.0`; restart |
| Host browser: "connection reset" or "empty response" (VirtualBox) | Forwarding rule exists, but nothing in the guest listens on the guest port on the network card | Check `ss -ltn` in the VM: is it `0.0.0.0:8080`? Does the rule's guest port match? |
| Host browser: "unable to connect" (VirtualBox) | No forwarding rule, wrong host port, or the rule could not bind the host port | Check the rule; if the host port is used by another host program, choose host port 18080 and browse there |
| Host browser waits, then times out (Hyper-V/UTM) | Wrong VM IP (it changed after a reboot), or a firewall | Run `hostname -I` again; if you enabled `ufw` in the VM, allow the port (C02) |
| A page answers on 8080, but it is HTML, a directory listing or "File not found" | A different program is on that port | `ss -ltnp`, then `ps -fp <PID>` to see which program it is |
| `IndentationError` or `SyntaxError` after editing | Mixed tabs/spaces, misaligned `elif`, missing colon | Compare with the `/menu` lines character by character; `python3 -m py_compile brewbase_mini.py` checks without running |
| Orders disappeared | The server restarted | Expected: in-memory state (section 4.6) |

**Debugging procedure, inside out:** (1) Is the process running? (its terminal, or `ps -ef \| grep brewbase`) (2) Is it listening, and on which address and port? (`ss -ltn`) (3) Does `127.0.0.1` work inside the VM? (4) Does the VM's own IP work inside the VM? (5) Does the host path work (forwarding rule or VM IP)? Stop at the first "no": that layer is broken.

**Security notes:** bind development servers to `127.0.0.1` unless you need outside access; give port-forwarding rules the host IP `127.0.0.1` so other devices on your network cannot reach your VM; never expose Python's built-in `http.server` to the internet.

## 10. Best practices

- **Make the bind address and port configuration, not code.** Environment variables (as here) or a settings file let the same code run safely in development (`127.0.0.1`) and in a deployment (`0.0.0.0` behind a firewall or load balancer).
- **Log the actual address and port at start-up**, after binding succeeds. "Listening on 127.0.0.1:8081" in a log answers half of all reachability questions.
- **Expose a cheap health endpoint** (`/healthz`) and use it first when testing.
- **Run exactly one copy under a service manager** in real deployments (systemd in C02-L11 and C01-L18) so restarts never leave an old copy holding the port.
- **Keep state out of the process.** Anything that must survive a restart or be shared between copies goes in a database or cache.
- **Test from the inside out** and write down each result; the first failing layer is the one to fix.
- **Follow the existing pattern when extending code.** Consistent routing and one `respond()` helper keep a growing service readable; new endpoints should look like the old ones.

## 11. Knowledge check

1. **(Multiple choice)** In brewbase-mini, which line actually claims port 8080?
   a) `PORT = int(os.environ.get("BREWBASE_PORT", "8080"))` b) `server = ThreadingHTTPServer((HOST, PORT), Handler)` c) `server.serve_forever()` d) `self.send_response(status)`
2. **(Multiple choice)** A server is started with `BREWBASE_HOST=127.0.0.1`. Which client can reach it?
   a) The host's browser through a VirtualBox forwarding rule b) curl in the VM using the VM's IP address c) curl in the VM using `127.0.0.1` d) A laptop on the same Wi-Fi
3. **(Conceptual)** Explain the difference between `0.0.0.0` and `127.0.0.1` when a server binds, and why you can browse to one but not the other.
4. **(Practical)** Write the two additions needed to give brewbase-mini a `GET /about` endpoint that returns `{"name": "brewbase-mini", "version": 1}`. Say where each goes.
5. **(Practical)** Which command shows whether anything is listening on TCP port 8080 in the VM, and which column tells you whether it accepts connections only from inside the VM?
6. **(Scenario)** After editing the server you run `python3 brewbase_mini.py` and get `OSError: [Errno 98] Address already in use`. List the steps to find and fix the cause.
7. **(Scenario)** The host browser (VirtualBox, forwarding rule host 8080 → guest 8080) shows "The connection was reset". Inside the VM, `curl http://127.0.0.1:8080/menu` returns the menu. What is the most likely cause, and which one command in the VM would confirm it?
8. **(Conceptual)** A colleague proposes running two copies of brewbase-mini on ports 8080 and 8081 behind a load balancer "for reliability". What problem will customers notice with orders, and why?

Answers with explanations: [`../exercises/L12_answers.md`](../exercises/L12_answers.md)

## 12. Practical assignment

**Add `GET /orders/{id}`.** The Brewbase front-end team wants to show one order's status without downloading every order. brewbase-mini v1 answers `GET /orders/1` with 404 (C01-L11). Extend it.

**Requirements:**

1. Working on your copy in `~/brewbase-mini`, add a route so that `GET /orders/<n>` returns the order with id `<n>` and status 200.
2. If no order has that id, or the id is not a number, return **404** with a JSON body containing an `error` key.
3. `GET /orders` (the full list) must keep working exactly as before.
4. Add an `order-status` command to `brewbase_client.py` (`python3 brewbase_client.py order-status 1`) that prints the status code and the order.
5. Write a test log: the exact curl or client commands you ran and their output, covering a found order, a missing order, a non-numeric id and the unchanged `/orders` list.
6. In two or three sentences, explain what would happen to `GET /orders/1` after a server restart, and why.

**Acceptance criteria:**

- After creating one order, `curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/orders/1` prints `200` and `.../orders/99` and `.../orders/abc` print `404`, each with a JSON body.
- `GET /orders`, `GET /menu`, `GET /hours` and `POST /orders` behave as before.
- The new route follows the existing pattern (one branch in `do_GET`, response through `respond()`).
- The client command works and reports a 404 without a Python traceback.
- The restart explanation mentions in-memory state.

Hints (open only after a real attempt): [`../exercises/L12_hints.md`](../exercises/L12_hints.md) · Reference solution (open last): [`../exercises/L12_solution.md`](../exercises/L12_solution.md)

## 13. Lesson summary

- A server **creates a socket, binds an address and port, listens, accepts, handles and responds** in a loop; Python's `ThreadingHTTPServer` and `BaseHTTPRequestHandler` do this for brewbase-mini.
- **Routing** maps method + path to handler code; unknown paths fall through to 404; adding an endpoint means adding data and one branch.
- Every response is **status + headers + body**; `Content-Type` and `Content-Length` describe the JSON body.
- **`127.0.0.1`** accepts only local connections; **`0.0.0.0`** accepts them on every address. Only one listener can own an address and port; a second gets **Address already in use**.
- **`ss -ltn`** answers "is it listening, and on which address and port?"; add `-p` for the process.
- From the host, a NAT VM is reached through **port forwarding** (VirtualBox) or the VM's own IP (Hyper-V, UTM, host-only); either way the server must listen on the network card's address.
- **Refused** means no listener; **reset/empty** through NAT means the forwarder could not reach one; **timeout** means the network; **HTML where JSON was expected** means the wrong program.
- Data in a variable lives only as long as the process; durable data belongs in a database (C01-M5).

## 14. Further learning

Optional. Our lesson is complete without these.

- [The Twelve-Factor App](https://12factor.net/) (Adam Wiggins and community): the "Config", "Port binding" and "Processes" factors describe exactly the habits brewbase-mini follows (settings from the environment, self-contained HTTP serving, stateless processes).
- [MDN Web Docs: HTTP](https://developer.mozilla.org/en-US/docs/Web/HTTP) (Mozilla): reference for every status code and header the server sends.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the command-line environment lecture covers job control (Ctrl+C, background processes) and remote machines.
