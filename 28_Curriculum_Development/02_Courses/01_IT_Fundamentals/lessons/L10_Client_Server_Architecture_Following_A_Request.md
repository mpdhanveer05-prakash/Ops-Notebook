---
id: C01-L10
course: C01
module: C01-M4
title: Client-server architecture - following a request
level: foundation
type: mixed
estimated_minutes: 90
prerequisites: [C01-L09]
environment: browser
cost: "Free"
tools: ["A current desktop browser with developer tools: Chrome, Edge, Firefox or Safari", "The Ubuntu 24.04 Desktop VM from C01-L05 with Firefox and Python 3.12 (for the local test site)", "curl (optional here; installed properly in C01-L11)"]
diagrams: [C01-D08]
labs: [C01-LAB10]
browser: {runtime: simulation, mode: practice, engine: SIM-NET}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Client-server architecture - following a request

## 1. Lesson introduction

You type `shop.brewbase.example/order` into a browser, press Enter, and a menu with photos appears in under a second. It feels like one action. In reality your browser just asked a naming service where that shop lives, opened a connection to a machine it had never heard of a moment earlier, asked it for a page, read the page, discovered it needed a dozen more files, fetched them from three or four different machines, and asked a program on yet another machine for today's menu, which in turn asked a database. Each of those steps can be slow, and each can fail.

Engineers spend a surprising amount of their working life on exactly this journey:

- "The site is down!" Is it? Or can the customer's computer simply not find out where the site is? (Section 4.4.)
- "The page takes eight seconds to load." Which of the 60 requests is slow, and is it even ours? (Section 4.10.)
- "We added a second server and now people keep getting logged out." Why would more capacity break logins? (Sections 4.7 and 4.9.)

**The problem this lesson solves:** without a picture of who talks to whom, in what order, a web application is a black box that either works or doesn't. With the picture, you can follow one request step by step, name the component responsible for each step, and look at the evidence your own browser collects about every request it makes. Every later course (networking in C04, APIs in C01-L11, load balancers, containers and Kubernetes) adds detail to this one journey.

## 2. Prerequisites

- You know that a **service** is a program that runs in the background and waits for connections on a **port** (C01-L09, section 4.8).
- You know what a process is and that one computer runs many at once (C01-L08).
- You can open a terminal in your Ubuntu VM and run a command (C01-L07, C01-L09).
- You can convert bytes to kilobytes (C01-L01).

**Self-check:**
1. When a web page loads, does your computer download *one* file or *many*? Guess a number for a typical news site.
2. Your browser knows the name `shop.brewbase.example`. What else must it know before it can send anything to that shop's computer?
3. If a restaurant gets very busy, it can buy a bigger kitchen or open a second one. Which of the two is easier, and what problem does a second kitchen create?

## 3. Learning objectives

After this lesson you will be able to:

1. **Describe** the client-server model with examples, and **contrast** it with peer-to-peer.
2. **Explain**, at an outline level, the roles of hostnames, IP addresses, port numbers and DNS in reaching a server.
3. **Trace** a web page request through browser, DNS, web server, application server and database, naming the tier each component belongs to.
4. **Distinguish** stateless from stateful servers and **explain** why one server is rarely enough.
5. **Use** the Network tab of browser developer tools to list the requests a page makes, with their method, status, type, size and timing.

## 4. Conceptual explanation

### 4.1 Clients, servers and services

In the **client-server model**, one program asks and another answers:

- A **client** is the program that **starts** a conversation because it wants something: a browser that wants a page, a phone app that wants your order history, a script that wants the current menu.
- A **server** is the program that **waits** for clients and answers them: a web server, a database server, a mail server.
- A **service** is the useful thing a server provides, and in practice the word is used for the server program itself ("the orders service"). In C01-L09 you met services as background programs managed by systemd; most of them exist to answer clients.

Three points that beginners often get wrong:

1. **Client and server are roles, not types of hardware.** A laptop can run a server program (you will in C01-L12), and a server computer constantly acts as a client, for example when the Brewbase orders service asks the database for data.
2. **The client always speaks first.** A web server never contacts your browser on its own initiative; it only answers.
3. **One server serves many clients**, most of which it has never met before; that is what makes the model scale.

**Why this split is so common:** the data and rules live in one place the organisation controls, while clients can be many, varied and untrusted. Change the price of a flat white on the Brewbase server, and every phone, laptop and shop till sees the new price on its next request.

### 4.2 Request and response

A client and a server communicate in **request-response** pairs. The client sends a **request**: a message saying what it wants. The server sends back a **response**: the answer, or a reason why there is no answer.

On the web, requests and responses follow **HTTP** (HyperText Transfer Protocol), an agreed format for these messages. You need only four parts of it now; C01-L11 shows the full message layout and C04 the protocol details:

| Part | In the request | In the response |
|---|---|---|
| **Method** | What the client wants to do: `GET` (fetch something) or `POST` (send something new, such as an order) | - |
| **Path** | Which thing on the server: `/order`, `/menu.json`, `/images/cup.svg` | - |
| **Status code** | - | A three-digit result: `200` OK, `404` not found, `500` server error, `304` "your saved copy is still good" |
| **Body** | Data sent with the request (an order) | The thing asked for: a page, an image, some JSON |

The single most important fact for this lesson: **a web page is not one request.** The first response is an **HTML document**, a text file describing the page. As the browser reads it, it finds references to other files it needs, and requests each of them separately:

- **CSS** (stylesheets): colours, fonts, layout.
- **JavaScript** (scripts): programs the browser runs to make the page interactive.
- **Images** and **fonts**.
- **JSON** (data): JavaScript running in the page asks an API for data such as today's menu. These requests are often labelled **fetch** or **XHR** in developer tools, after the browser features that make them.

A simple personal site may need 5 requests; a news site with advertising often needs well over 100, from dozens of different servers. You will count them yourself in the lab.

### 4.3 Finding the server: hostname, IP address and port

To send a request, a client needs to know **which computer** and **which program on that computer**.

**IP address: which computer.** Every device on a network has an **IP address** (Internet Protocol address), a number that identifies it, the way a postal address identifies a building. You will meet two forms:

- **IPv4**: four numbers from 0 to 255 separated by dots, such as `203.0.113.10`: four bytes, 32 bits (C01-L01), about 4.3 billion addresses in total.
- **IPv6**: a much longer hexadecimal form, such as `2001:db8::10`, created because IPv4 addresses ran out.

`127.0.0.1` (IPv4) and `::1` (IPv6) both mean **"this same computer"** (**loopback**); a request to them never leaves the machine. C04 covers addressing properly, including private ranges such as the `10.0.2.15` your VM uses.

**Hostname: a name for people.** Nobody wants to type `203.0.113.10`. A **hostname** (or **domain name**) such as `shop.brewbase.example` is a human-friendly name for one or more IP addresses. Names also let the organisation move its service to a different machine with a different address without telling every customer. Something has to translate names into addresses: that is DNS, section 4.4.

**Port: which program.** One computer runs many services at once. The **port number** (1 to 65535) picks which one, the way a flat number picks one home inside a building. You saw in C01-L09 that a service *listens* on a port. Some ports are conventional, so clients do not have to be told:

| Port | Used for |
|---|---|
| 80 | HTTP (unencrypted web) |
| 443 | HTTPS (encrypted web) |
| 53 | DNS |
| 22 | SSH (remote command line, C02) |
| 5432 | PostgreSQL (C01-L15) |

When you type `https://shop.brewbase.example/order`, the browser uses port 443 because the scheme is `https`. A URL can also name the port explicitly: `http://127.0.0.1:8000/` means "the program listening on port 8000 on this computer". Development servers often use 8000 or 8080 so they do not need the special permissions that ports below 1024 require (C01-L12).

Putting it together: **hostname → (DNS) → IP address, plus port → one listening program on one computer.**

### 4.4 DNS: from a name to an address

**The analogy.** DNS (the **Domain Name System**) is often called the internet's phone book: you look up a name, you get a number. That picture is useful for one sentence: DNS turns `shop.brewbase.example` into `203.0.113.10`.

**The accurate version.** There is no single book. DNS is a worldwide, distributed database in which each organisation runs the part for its own names, and the answers are fetched on demand and remembered for a while. A lookup goes like this:

1. **Your computer checks locally first.** The operating system's **stub resolver** looks in its **cache** (answers it received recently) and in the **hosts file** (`/etc/hosts` on Linux and macOS, `C:\Windows\System32\drivers\etc\hosts` on Windows), a small local list of names and addresses that overrides DNS. On Ubuntu, a local service called `systemd-resolved` does this job and listens on `127.0.0.53` port 53; you saw it in the `ss -ltn` output of C01-L09.
2. **It asks a recursive resolver.** If the answer is not local, your computer asks a **recursive resolver**, a DNS server whose job is to find answers on behalf of clients. At home this is usually your router or your internet provider's server; public resolvers such as `1.1.1.1`, `8.8.8.8` and `9.9.9.9` also exist; companies run their own.
3. **The resolver walks the hierarchy.** Names are read right to left. The resolver asks a **root server** "who handles `.example`?", then that **top-level domain (TLD)** server "who handles `brewbase.example`?", then Brewbase's **authoritative server**, the one that actually holds Brewbase's records: "what is the address of `shop.brewbase.example`?"
4. **The answer comes back with a TTL.** Each answer carries a **time to live** (TTL), for example 300 seconds. The resolver and your computer **cache** it for that long, so the next lookup takes almost no time and the root and TLD servers are not asked about every click.

The answer is a **record**. The two you will meet most are **A** (a name's IPv4 address) and **AAAA** (its IPv6 address). A **CNAME** says "this name is an alias of that other name". C04 covers record types, zones and the tools `dig` and `nslookup`.

Where the phone-book analogy fails, and why it matters:

- **Caching means changes are not instant.** If Brewbase moves its shop to a new address, some customers keep using the old one until their cached answer's TTL expires.
- **One name can give different answers** to different clients, for example the nearest of several data centres, or several addresses so that clients spread themselves across servers.
- **DNS is a dependency of almost everything.** If names cannot be resolved, the browser says something like "server not found" or "this site can't be reached" **even though every server is running perfectly.** It is one of the first things to check when "everything is down".

### 4.5 Connecting, and then asking

Once the browser has an IP address, three more things happen before the first byte of the page arrives. You need the names and the order now; C04 explains how each works:

1. **TCP connection.** The browser opens a **connection** to the IP address and port using **TCP** (Transmission Control Protocol), which guarantees that bytes arrive complete and in order. Opening it takes a short exchange of messages called a *handshake*. If nothing listens on that port, the server's operating system refuses at this point ("connection refused"), before HTTP is even involved.
2. **TLS (for HTTPS only).** For `https://` URLs, the browser and server then set up **TLS** (Transport Layer Security): the server proves its identity with a **certificate**, and both agree on keys to encrypt everything that follows. The padlock icon in the address bar means this succeeded.
3. **HTTP request and response.** Only now does the browser send `GET /order`, wait while the server works out the answer, and receive the response.

Each step costs network round trips, which is why browsers **reuse** a connection for many requests and why developer tools split each request's time into DNS, Connecting, TLS, Waiting and Receiving (section 4.10). The browser-practice simulation on this lesson's page walks one request through these steps.

### 4.6 Tiers: presentation, application and data

A real web application splits the server side into layers called **tiers**, each with one job. The classic arrangement has three:

| Tier | Job | Typical software | In Brewbase |
|---|---|---|---|
| **Presentation** | What the user sees and touches: pages, styles, scripts, images | The browser or mobile app, plus a **web server** (NGINX, Apache, IIS) that hands out the page files | The `web` front end, a set of static files served by NGINX |
| **Application** (logic) | The rules: what is on the menu, is this order valid, what does it cost | An **application server**: a program in Node.js, Java, .NET, Python, Go... | `orders-api` (Node.js) and `inventory-api` (.NET) |
| **Data** | Keeping information safely and sharing it | A **database server**: PostgreSQL, MySQL, SQL Server... | PostgreSQL |

Two terms that are easy to mix up:

- A **web server** answers HTTP requests quickly, especially for **static** files (the same for everyone, such as `style.css`). It often also acts as a **reverse proxy**: it forwards requests for, say, `/api/...` to the application server and passes the answer back, so the browser only ever talks to the web server.
- An **application server** runs the organisation's own code and produces **dynamic** answers, different for each request (your order, today's menu).

**Why split?** Each tier can be changed, secured and scaled on its own: new page styles without touching order logic, a database on a private network no browser can reach, ten application copies sharing one database. For troubleshooting it means **the browser never talks to the database**: in a page's recorded requests the data tier is invisible, and you see only its effect through the application tier's answers. Small systems may combine tiers in one program (brewbase-mini in C01-L12), but the tiers are still there as ideas.

### 4.7 Stateless and stateful servers

**State** is information a server remembers between requests: who is logged in, what is in a basket, which step of a checkout you are on.

- A **stateful** server keeps such information in its own memory between requests. The next request from the same client must come back to *that* server, because only it remembers.
- A **stateless** server keeps nothing about a client between requests. Every request carries everything needed to answer it (for example a login token, C01-L11) or the server looks the information up in a shared place, such as a database or a cache. **Any** copy of the server can answer **any** request.

HTTP itself is stateless: each request stands on its own. Websites that "remember" you do it by having the browser send a small piece of identifying text with every request (a **cookie** or a token), which the server uses to look you up.

State has to live somewhere. Good designs **push it down to the data tier**, which is built to keep it safely, and keep the presentation and application tiers stateless. Databases are therefore stateful by nature and the hardest tier to scale (C01-L15, C26). In C01-L12 you will see the cost of in-memory state: brewbase-mini forgets every order when it restarts.

### 4.8 The alternative: peer-to-peer

In a **peer-to-peer** (P2P) system, there is no central server. Every participant, called a **peer**, is both client and server: it asks other peers for things and answers their requests.

| | Client-server | Peer-to-peer |
|---|---|---|
| Who answers | A server the organisation controls | Any participant |
| Where the data lives | Centrally, in one place | Spread across the peers |
| Capacity | Fixed by the servers you pay for | Grows as more peers join, since each brings its own bandwidth |
| Control and trust | Easy: one owner sets the rules, sees everything, fixes data | Hard: no one is in charge; peers may be slow, offline or dishonest |
| Failure | Server down → everyone affected | One peer down → others carry on |
| Examples | Websites, APIs, email, online banking, Brewbase | BitTorrent file sharing, some video-call traffic sent directly between participants, blockchain networks |

Many systems mix the two: a video-calling service uses central servers to introduce the participants, then sends audio and video directly between them when it can. For Brewbase, client-server is the natural choice: one correct menu, one record of each order, one owner responsible.

### 4.9 Load: why one server is not enough

**Load** is the work arriving at a server: requests per second, and how expensive each is. CPU, memory (C01-L08), disk, network bandwidth and open connections are all limited. Near a limit, requests queue and slow down; past it, they fail (`503 Service Unavailable`) or time out. Brewbase's morning rush, 07:30 to 09:00, brings many times the average order rate. There are two ways to add capacity:

- **Scale up (vertical):** a bigger machine, with more CPU and memory. Simple, but there is a largest machine you can buy, upgrades often mean downtime, and it is still **one** machine.
- **Scale out (horizontal):** more machines running copies of the same service. There is (almost) no ceiling, and if one copy fails the others carry on. But something must share requests between the copies.

That something is a **load balancer**: a component that receives every request at one address and forwards each to one of several healthy copies (C04 explains how). It typically checks each copy's health endpoint, like brewbase-mini's `/healthz` in C01-L12, and stops sending traffic to copies that fail.

Even at low load, **one server is a single point of failure**: a hardware fault, an update or a bad deployment takes the whole service down, whereas copies behind a load balancer can be replaced one at a time.

Scaling out has a precondition you already know: **the copies must be stateless.** If each copy kept baskets in its own memory, consecutive requests would land on different copies and customers would see items appear and vanish. This is the answer to the third question in section 1.

### 4.10 Seeing it yourself: the Network tab

Every modern desktop browser includes **developer tools** ("devtools"), and their **Network** panel records every request the page makes. Opening it:

| Browser | Shortcut (Windows, Linux) | Shortcut (macOS) |
|---|---|---|
| Chrome, Edge | F12 or Ctrl+Shift+I, then the **Network** tab | Cmd+Option+I, then **Network** |
| Firefox | Ctrl+Shift+E opens Network directly (F12 opens devtools) | Cmd+Option+E |
| Safari | - | First enable **Settings → Advanced → Show features for web developers**, then Cmd+Option+I and the **Network** tab |

The panel only records while it is open, so **open it first, then load or reload the page.** Each request is one row. The columns differ slightly between browsers, but these are always there (you can right-click the column header to add hidden ones, such as **Domain** or **Protocol**):

| Column | What it tells you |
|---|---|
| **Name / File** | The path (or file name) requested; hover to see the full URL including the hostname |
| **Method** | `GET` for almost everything; `POST` when the page sends data |
| **Status** | The status code: `200` OK, `304` Not Modified (the browser's saved copy is still valid), `404`, `5xx`... Firefox may show "cached" when the file came from the browser's own store without any request leaving the computer |
| **Domain** | Which server answered. More than one domain is normal: images may come from an image server, fonts and analytics from **third parties** (other companies' servers) |
| **Type** | Document (HTML), stylesheet, script, image, font, fetch/xhr (usually JSON) |
| **Initiator** | What caused the request: the HTML parser, a script, a stylesheet. This shows the chain "page → script → JSON" |
| **Transferred** and **Size** | *Transferred* is the bytes that crossed the network, including headers and after compression; *Size* (or *resources*) is the file's own size after decompression. A file served from the cache transfers almost nothing |
| **Time** and **Waterfall** | How long the request took, and a bar showing *when* it started and its phases: waiting in the browser's queue, **DNS lookup**, **connecting** (TCP), **TLS**, **waiting** (from sending the request to the first byte of the answer: mostly the server thinking), **receiving** (downloading) |

Useful controls:

- **Disable cache** (a checkbox): fetch everything again, as a first-time visitor would; it applies only while devtools are open.
- **Filter buttons** (Doc, CSS, JS, Fetch/XHR, Img, Font...) show one type only. **Preserve log** (Chrome, Edge) or **Persist Logs** (Firefox) keeps the list across reloads.
- **The summary bar**: number of requests, bytes transferred and timings. **Finish** is when the last request ended; **DOMContentLoaded** when the HTML had been read; **Load** when the page and all its images, styles and scripts had arrived.

The waterfall shows section 4.2 directly: the HTML document alone at the start, a burst of CSS, JavaScript and images once it has been read, then JSON requests started by scripts. A long bar far to the right is the request that kept the page busy; the Domain column tells you whose it was.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Client | Program that starts a conversation to ask for something | "Customer", or a type of computer |
| Server | Program that waits for and answers requests; also a computer built to run such programs | Always a big machine (a laptop can run a server) |
| Request / response | The client's message and the server's answer, as a pair | A connection (which can carry many request-response pairs) |
| IP address | Number identifying a device on a network (IPv4 `203.0.113.10`, IPv6 `2001:db8::10`) | Hostname (the human-friendly name) |
| Port | Number choosing one listening program on a device | IP address |
| DNS | Distributed system that translates names into addresses (and more) | A web server; "the internet" |
| Recursive resolver | DNS server that finds answers on clients' behalf and caches them | Authoritative server (holds the actual records) |
| TTL | How long a DNS answer may be cached | Timeout |
| Tier | Layer of an application: presentation, application, data | A physical machine (one machine can host several tiers) |
| Web server | Serves static files and forwards dynamic requests | Application server (runs the business logic) |
| Stateless server | Remembers nothing about clients between requests | A server with no data at all |
| Peer-to-peer | Design where every participant is both client and server | Client-server |
| Load balancer | Spreads requests across several copies of a service | DNS (which can also spread clients, but more coarsely) |

## 5. Architecture and working principles

```mermaid
%% C01-D08 Journey of a web request through tiers
sequenceDiagram
    autonumber
    actor U as Customer
    participant B as Browser (client)
    participant R as DNS resolver
    participant W as Web server (presentation tier)
    participant A as Orders API (application tier)
    participant D as Database (data tier)
    U->>B: Types shop.brewbase.example/order
    B->>R: What is the address of shop.brewbase.example?
    R-->>B: 203.0.113.10 (cached for the TTL)
    B->>W: Connect to 203.0.113.10 port 443, set up TLS
    B->>W: GET /order
    W-->>B: 200 HTML document
    B->>W: GET style.css, app.js, logo.svg (parallel requests)
    W-->>B: 200 or 304 for each file
    B->>W: GET /api/menu (started by app.js)
    W->>A: Forward GET /api/menu
    A->>D: SELECT the available menu items
    D-->>A: Rows
    A-->>W: 200 JSON menu
    W-->>B: 200 JSON menu
    B-->>U: Page shows today's menu
```

*Figure C01-D08: one page load followed through DNS and the three tiers.*

1. The customer gives the browser a URL. The browser is the client; it will start every exchange that follows.
2. The browser needs an address for the hostname, so the operating system asks the DNS resolver (unless the answer is already cached).
3. The resolver returns the IP address, which is cached for the TTL so the next lookups are instant.
4. The browser opens a TCP connection to that address on port 443 and sets up TLS, because the URL is `https`.
5. It sends the first HTTP request, for the page itself.
6. The web server answers with the HTML document.
7. Reading the HTML, the browser finds the stylesheet, the script and the logo and requests them, several at once.
8. The web server sends each file, or `304 Not Modified` where the browser's cached copy is still valid.
9. The script runs in the browser and asks for today's menu as JSON.
10. The web server does not know the menu; acting as a reverse proxy, it forwards the request to the orders API.
11. The orders API asks the database for the menu.
12. The database returns the rows.
13. The orders API turns the rows into JSON and answers.
14. The web server passes the answer back to the browser.
15. The script puts the menu into the page and the customer sees it.

*Alt text: A sequence diagram with six participants: customer, browser, DNS resolver, web server, orders API and database. The browser first asks the resolver for the shop's address, then connects to the web server, receives the HTML page and its files, and finally requests the menu as JSON; the web server forwards that request to the orders API, which queries the database and returns the menu to the browser through the web server.*

**Working principles to take away:**

- **Every arrow is a client talking to a server.** The web server is a server to the browser and a client of the orders API; the orders API is a server to the web server and a client of the database.
- **Each hop can fail on its own, and fails differently.** A DNS failure means the browser never gets an address (step 3). A stopped web server means the connection is refused (step 4). A crashed orders API typically makes the web server return a `502` or `503` to the browser (step 14) while the page itself still loads. A database problem typically surfaces as a `500` from the API. Knowing which step produced the error tells you which component to look at.
- **The browser sees only the first tier.** Steps 10 to 13 happen behind the web server and never appear in the browser's Network tab; you see only the result in step 14 and its timing. The "Waiting" time of that request includes everything the API and the database did.
- **Most arrows repeat many times** (steps 7-8 dozens of times on a real page); caching of DNS answers and files is what keeps this fast.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about particular companies.

**"The site is down" that was DNS.** A bakery chain moves its online shop to a new hosting provider over a weekend. The DNS record is updated to the new address on Saturday and the old server is switched off on Sunday. On Monday, many customers still cannot reach the shop: the record had a TTL of 86,400 seconds (24 hours), and resolvers that had cached the old answer kept using it, while engineers in the office, whose cache had refreshed, saw everything working. The team's lessons: lower the TTL (for example to 300 seconds) a day *before* a move, keep the old server running until the old TTL has passed, and ask users what address *their* computer resolved.

**The slow page that wasn't ours.** An online magazine's pages start taking six seconds to finish loading. The developers' own servers look healthy: response times under 100 ms. An engineer opens the Network tab with the cache disabled and sorts by time: the site's own files arrive within half a second, but one request to a third-party advertising domain takes five seconds, and the page's **Load** time waits for it. The fix is to load that script so it cannot hold up the page. The key move was **measuring every request** instead of assuming the team's own server was slow.

**More servers, more logouts.** A ticket-booking service keeps each user's login session in the memory of its single application server. Before a big sale, the team adds two more servers behind a load balancer. During the sale, users are logged out at random: their next request reaches a server that has never seen their session. Moving sessions into a shared store (a database or a cache such as Valkey) makes the application tier stateless; the same three servers then work correctly. Making the tier stateless is usually the first step before scaling out.

## 7. Technical demonstration

Two parts: a look at names and addresses with Python, which works on any operating system, and a tiny local website in your Ubuntu VM that you inspect with Firefox's Network tab. The Python, server-log and curl outputs below were checked by running the same commands with Python 3.13 and curl 8 on a Windows 11 computer; where Ubuntu prints something different, the Ubuntu form is shown and the difference is noted. Addresses, times and dates on yours will differ.

### 7.1 From hostname to address (any OS with Python 3)

Open Python's interactive prompt (`python3` on Linux and macOS, `py` on Windows; C01-L01 section 7):

```python
>>> import socket
>>> socket.gethostbyname('localhost')
'127.0.0.1'
>>> socket.gethostbyname('example.com')
'104.20.23.154'
>>> socket.gethostbyname('menu.brewbase.invalid')
Traceback (most recent call last):
  ...
socket.gaierror: [Errno -2] Name or service not known
```

**What happened:**
- `gethostbyname` asks the operating system's resolver for an IPv4 address, exactly what a browser does before connecting. `localhost` is answered from the hosts file without leaving your computer.
- `example.com` is a real name reserved for documentation; its answer came from DNS. **Yours may differ**: the organisation behind it publishes several addresses and changes them over time, and that is normal.
- `menu.brewbase.invalid` cannot exist (`.invalid` is reserved for names that must never resolve), so the resolver reports failure. The last line on Ubuntu reads `[Errno -2] Name or service not known`; on Windows the same error reads `[Errno 11001] getaddrinfo failed`. A browser shows this situation as "Server not found" or "This site can't be reached".

**Common errors:** `socket.gaierror` for a name you are sure exists usually means the machine has no network or no working DNS server (in a VM, check its network as in C01-L06). `NameError: name 'socket' is not defined` means you skipped `import socket`.

### 7.2 One page, many requests (Ubuntu 24.04 VM)

**Create a five-file website.** In a terminal in the VM, paste this block. It creates a folder `~/c01-lab10-site` containing an HTML page, a stylesheet, an image, a script and a JSON file. (`cat > FILE <<'EOF'` writes the lines that follow into FILE, up to the line `EOF`; C02 explains it.)

```bash
# Ubuntu 24.04
mkdir -p ~/c01-lab10-site && cd ~/c01-lab10-site
cat > index.html <<'EOF'
<!doctype html>
<html>
<head>
  <meta charset="utf-8">
  <title>Brewbase - Northbridge</title>
  <link rel="stylesheet" href="style.css">
</head>
<body>
  <h1>Brewbase Northbridge</h1>
  <img src="cup.svg" alt="A coffee cup" width="80">
  <p>Today's specials:</p>
  <ul id="specials"><li>loading...</li></ul>
  <script src="app.js"></script>
</body>
</html>
EOF
cat > style.css <<'EOF'
body { font-family: sans-serif; max-width: 40em; margin: 2em auto; }
h1 { color: #6b3e26; }
EOF
cat > cup.svg <<'EOF'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect x="10" y="20" width="36" height="34" rx="6" fill="#6b3e26"/><path d="M46 28h6a6 6 0 0 1 0 12h-6" stroke="#6b3e26" stroke-width="4" fill="none"/></svg>
EOF
cat > app.js <<'EOF'
fetch("specials.json")
  .then((response) => response.json())
  .then((items) => {
    document.getElementById("specials").innerHTML =
      items.map((item) => `<li>${item.name}: ${item.price}</li>`).join("");
  });
EOF
cat > specials.json <<'EOF'
[{"name": "Masala chai", "price": "3.10"}, {"name": "Cold brew", "price": "3.60"}]
EOF
wc -c *
```

```text
 217 app.js
 217 cup.svg
 358 index.html
  83 specials.json
  92 style.css
 967 total
```

The page references three files directly (`style.css`, `cup.svg`, `app.js`); `app.js` then asks for `specials.json`, the "data from an API" of this tiny site.

**Start a web server.** Python includes a simple one that serves the files in a folder:

```bash
# Ubuntu 24.04, same terminal
python3 -m http.server 8000 --bind 127.0.0.1
```

```text
Serving HTTP on 127.0.0.1 port 8000 (http://127.0.0.1:8000/) ...
```

The terminal is now occupied by a server process listening on port 8000 of the loopback address (C01-L09). `--bind 127.0.0.1` keeps it private to the VM. Leave it running.

**Watch the page load.** Open Firefox in the VM, press **Ctrl+Shift+E** to open the Network panel, tick **Disable Cache**, then go to `http://127.0.0.1:8000/`. You should see:

- One **document** row (`/`, status 200), then **stylesheet**, **image** (`cup.svg`) and **script** rows, then a row for `specials.json` whose type is JSON or fetch and whose **Initiator** is `app.js`.
- The page itself showing the two specials, which proves the script ran and fetched the JSON.
- In the terminal running the server, one log line per request:

```text
127.0.0.1 - - [12/Nov/2026 10:15:02] "GET / HTTP/1.1" 200 -
127.0.0.1 - - [12/Nov/2026 10:15:02] "GET /style.css HTTP/1.1" 200 -
127.0.0.1 - - [12/Nov/2026 10:15:02] "GET /cup.svg HTTP/1.1" 200 -
127.0.0.1 - - [12/Nov/2026 10:15:02] "GET /app.js HTTP/1.1" 200 -
127.0.0.1 - - [12/Nov/2026 10:15:02] "GET /specials.json HTTP/1.1" 200 -
127.0.0.1 - - [12/Nov/2026 10:15:02] code 404, message File not found
127.0.0.1 - - [12/Nov/2026 10:15:02] "GET /favicon.ico HTTP/1.1" 404 -
```

The `favicon.ico` request is the browser looking for a tab icon on its own initiative; this site has none, hence the 404. Browsers differ in whether they show that request in the Network panel, but the server log never lies about what arrived.

**Now see caching.** Untick **Disable Cache** and reload with F5. Some rows now show status **304** (or "cached" in the Transferred column): the browser asked "has this changed since my copy?" (or did not ask at all), and the server answered "Not Modified" without resending the file. Their Transferred size drops to a few hundred bytes of headers or to nothing. This is why repeat visits to a site are faster than the first.

**Read the summary bar.** At the bottom of the panel Firefox shows the number of requests, the total size of the files and the bytes transferred, and the **Finish**, **DOMContentLoaded** and **load** times. With the cache disabled, the transferred figure is larger than the 967 bytes of the five files, because every response also carries its HTTP headers (and the 404 page for the icon counts too).

**Common errors:** "Unable to connect" in Firefox means the server is not running or you used another port; look at the terminal. A directory listing instead of the page means the server was started in the wrong folder (it serves the folder it was started in). If the list in the Network panel is empty, it was opened after the page loaded: reload.

Stop the server with **Ctrl+C** when you have finished. The site's folder is used again in the lab.

### 7.3 One request in close-up (optional; needs curl, which C01-L11 installs)

`curl -v` prints the conversation for one request. Lines starting `>` are what the client sent, `<` what the server answered:

```bash
# Ubuntu 24.04, second terminal, while the server from 7.2 is running
curl -v http://127.0.0.1:8000/specials.json
```

```text
*   Trying 127.0.0.1:8000...
> GET /specials.json HTTP/1.1
> Host: 127.0.0.1:8000
> User-Agent: curl/8.5.0
> Accept: */*
>
< HTTP/1.0 200 OK
< Server: SimpleHTTP/0.6 Python/3.12.3
< Date: Thu, 12 Nov 2026 10:18:40 GMT
< Content-type: application/json
< Content-Length: 83
< Last-Modified: Thu, 12 Nov 2026 10:14:55 GMT
<
[{"name": "Masala chai", "price": "3.10"}, {"name": "Cold brew", "price": "3.60"}]
```

(curl prints a few more `*` lines about the connection; their exact wording depends on the curl version.) You can see method, path, status code and body from section 4.2, and `Content-Length: 83`, the same 83 bytes `wc -c` reported. C01-L11 is entirely about requests like this one.

**Timing the phases of a real request.** With internet access, curl can report when each phase of section 4.5 finished. Each figure is the time since the start, in seconds:

```bash
# Ubuntu 24.04 (needs internet)
curl -s -o /dev/null -w 'dns %{time_namelookup}  tcp %{time_connect}  tls %{time_appconnect}  first-byte %{time_starttransfer}  total %{time_total}\n' https://example.com/
```

```text
dns 0.021301  tcp 0.099689  tls 0.208495  first-byte 0.260474  total 0.260587
```

This example was measured with curl 8 on a Windows 11 laptop on an office network (curl on Ubuntu prints the same format); yours will differ, and running it twice usually shows a faster DNS figure the second time (cache). Subtracting gives the phases: DNS about 21 ms, TCP connection about 78 ms, TLS about 109 ms, waiting for the server about 52 ms. On this connection, setting up the conversation took longer than the server took to answer, which is why browsers reuse connections.

## 8. Hands-on lab

The full lab is in [`../labs/LAB10_Watch_A_Web_Page_Load/README.md`](../labs/LAB10_Watch_A_Web_Page_Load/README.md). Summary:

- **Objective:** record and explain everything a browser does to load two pages: your local test site and a real news site.
- **Environment and cost:** a desktop browser on your host computer, plus Firefox and Python in your Ubuntu VM for the local site; free; about 40 minutes.
- **You will:** load each page with the Network tab open and the cache disabled; record the number of requests, the domains contacted, the status codes, the total transferred size and the types of content (HTML, images, scripts, JSON); find the slowest request and who served it; then draw a labelled sketch of the request flow for one page.
- **Validation:** a completed observation table for both pages and a sketch with at least five labelled components (browser, DNS, the site's web server and at least two others), checked against the criteria in the lab.

**Browser practice:** the SIM-NET simulation on this lesson's page lets you step one request through DNS, TCP, TLS and HTTP, and see what each failure looks like, without installing anything.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix or next step |
|---|---|---|
| "Server not found", "This site can't be reached... DNS", `Could not resolve host` | The name could not be turned into an address: typo, no internet, DNS server unreachable, or the name does not exist | Check spelling; test another site; test a name lookup (section 7.1). If addresses work and names do not, it is DNS |
| "Unable to connect", "Connection refused" | The address was found and reached, but nothing listens on that port | The service is stopped, or you used the wrong port (C01-L09, C01-L12) |
| The browser waits a long time, then "timed out" | Packets are not getting any answer: wrong address, network down, a firewall dropping traffic | Check the address and the network path (C04) |
| Page loads but parts are missing, Network tab shows red rows (404) | The page refers to files that are not on the server (renamed, not deployed) | Read the failing URL in the Network tab; fix the file or the reference |
| Page shell appears but data never fills in; a fetch row shows 500, 502 or 503 | The application tier (or the database behind it) failed; the web server is fine | Look at the API that request went to; 502/503 often mean the application server is down or overloaded |
| Numbers change every time you reload | Caching: later loads use 304s and cached files | Tick **Disable cache** for first-visit measurements; record which you measured |
| A colleague says "works for me" while users fail | Different DNS caches, networks or browser caches | Ask what address *they* resolved, and test with cache disabled from outside the office |

**Debugging habit:** when a page "doesn't work", place the failure on the journey of section 5. No address → DNS. No connection → network or stopped service. A status code → the server answered; 4xx says the request was wrong, 5xx says the server side failed. That one question, "how far did the request get?", is the foundation of the layered method in C01-L18.

**Security notes:** the Network panel shows request headers, which can contain your login cookies or tokens; never paste screenshots or exported HAR files from logged-in sessions into public places. Do your measurements on public pages while logged out.

## 10. Best practices

- **Measure before you guess.** Open the Network tab, disable the cache and look at the waterfall before deciding which component is slow.
- **Separate tiers and keep the middle stateless.** Let the data tier hold state; let any copy of the application tier answer any request. This makes scaling out and replacing servers safe.
- **Never rely on a single server** for anything customers use; two copies behind a load balancer, with health checks, survive both failures and maintenance.
- **Treat DNS as production infrastructure.** Plan TTLs before changes, monitor that your names resolve, and remember it when "everything is down".
- **Count your third parties.** Every external domain on your page is someone else's server your page depends on, for speed, availability and privacy.
- **Cache files that rarely change**; the fastest request is the one that never crosses the network.

## 11. Knowledge check

1. **(Multiple choice)** Which statement about clients and servers is correct?
   a) A server is always a large computer in a data centre b) A server starts conversations by sending data to clients c) The same program can be a server to one program and a client of another d) Clients cannot run on servers
2. **(Multiple choice)** In `https://shop.brewbase.example:8443/order`, what does `8443` choose?
   a) The computer b) The program (service) on the computer c) The DNS resolver d) The encryption method
3. **(Conceptual)** DNS is often described as "the internet's phone book". Give two ways in which DNS is *not* like a single phone book, and one practical consequence of each.
4. **(Scenario)** Customers report that `shop.brewbase.example` shows "This site can't be reached". From inside the data centre, an engineer can open the shop by its IP address, `203.0.113.10`, and the orders API's health endpoint answers 200. Which step of the journey has most likely failed, and what would you check first?
5. **(Conceptual)** Explain the difference between a stateless and a stateful server, and say which Brewbase tier should hold state and why.
6. **(Multiple choice)** Which of these is best served by a peer-to-peer design?
   a) Recording customers' card payments b) Distributing a large free software download to a million people at once c) Showing the one official Brewbase menu d) Checking a password at login
7. **(Practical)** In the Network tab you see a row for `logo.svg` with status `304`, Transferred `0.3 kB` and Size `12 kB`. Explain what happened.
8. **(Scenario)** On Saturday mornings, Brewbase's single orders-API server runs at 100% CPU and customers see `503` errors. Describe the two ways to add capacity, recommend one, and state what must be true of the orders API for your recommendation to work.
9. **(Practical)** On a page you are inspecting, the request `GET /api/menu` shows status 200, type fetch, and a Waiting time of 900 ms while every other request waits under 50 ms. Which tier answered the browser, which tiers might be responsible for the 900 ms, and why can you not see the database in the Network tab?

Answers with explanations: [`../exercises/L10_answers.md`](../exercises/L10_answers.md)

## 12. Practical assignment

**Explain a slow order page.** Brewbase's customer-support team reports that the order page "feels slow" and that one menu photo is missing. A developer exported the Network tab for one first visit (cache disabled) and sent you this table. Start time and duration are in milliseconds from the moment the user pressed Enter; requests 12 and 13 happened after the customer clicked **Order**.

| # | Method | Domain | Path | Type | Status | Transferred | Start (ms) | Duration (ms) |
|---|---|---|---|---|---|---|---|---|
| 1 | GET | shop.brewbase.example | /order | document | 200 | 6.1 kB | 0 | 120 |
| 2 | GET | shop.brewbase.example | /assets/app.css | stylesheet | 200 | 14.2 kB | 130 | 45 |
| 3 | GET | shop.brewbase.example | /assets/app.js | script | 200 | 182.4 kB | 130 | 210 |
| 4 | GET | shop.brewbase.example | /assets/logo.svg | image | 304 | 0.3 kB | 135 | 30 |
| 5 | GET | fonts.typeface.example | /css?family=Brew+Sans | stylesheet | 200 | 1.1 kB | 132 | 95 |
| 6 | GET | fonts.typeface.example | /files/brew-sans.woff2 | font | 200 | 38.0 kB | 230 | 140 |
| 7 | GET | stats.visitcount.example | /collect.js | script | 200 | 46.8 kB | 132 | 1,850 |
| 8 | GET | shop.brewbase.example | /api/menu | fetch (JSON) | 200 | 3.4 kB | 345 | 85 |
| 9 | GET | img.brewbase.example | /menu/flat-white.jpg | image | 200 | 92.5 kB | 440 | 160 |
| 10 | GET | img.brewbase.example | /menu/masala-chai.jpg | image | 200 | 88.1 kB | 440 | 155 |
| 11 | GET | img.brewbase.example | /menu/almond-croissant.jpg | image | 404 | 0.4 kB | 440 | 40 |
| 12 | POST | shop.brewbase.example | /api/orders | fetch (JSON) | 201 | 0.6 kB | 2,600 | 240 |
| 13 | GET | shop.brewbase.example | /api/orders/1182 | fetch (JSON) | 200 | 0.5 kB | 2,900 | 60 |

**Requirements:**

1. Summarise the recording: number of requests; number of domains and requests per domain; total transferred in kB; how many requests of each type; every status code that appears, with its meaning.
2. For each request, say whether it was answered by Brewbase or by a third party, and which tier of section 4.6 produced the answer. Name one tier that is involved in this page but appears in no row, and explain why.
3. Find (a) the request that finishes last before the customer clicks **Order**, and when; (b) when the last request finishes if that one is left out; (c) the cause of the missing photo.
4. Draw a labelled sketch (on paper, photographed, or as a text diagram) of the request flow for this page with at least **six** components, including where DNS is used and which component talks to the database.
5. Write a short recommendation (at most five sentences) to the support team explaining "feels slow" and the missing photo in plain language, with the numbers that support it.

**Acceptance criteria:**

- Request, domain, type and status counts are exactly right; the total is within 0.5 kB of the reference.
- Every request is classified as first-party or third-party correctly, and the tier assignment is consistent with section 4.6.
- The last-finishing request and both end times are correct to the millisecond (start + duration).
- The sketch has at least six correctly connected, labelled components, shows DNS, and shows the database behind the application tier, not connected to the browser.
- The recommendation names the slow third-party request and the missing image file, and uses no unexplained jargon.

Hints (open only after a real attempt): [`../exercises/L10_hints.md`](../exercises/L10_hints.md) · Reference solution (open last): [`../exercises/L10_solution.md`](../exercises/L10_solution.md)

## 13. Lesson summary

- A **client** starts a conversation; a **server** waits and answers. These are roles: one program is often both, and one server answers many clients.
- Web communication is **request and response** over HTTP: method and path in, status code and body out. A page is **many requests**: HTML first, then CSS, scripts, images, fonts and JSON.
- A server is reached by **IP address** (which computer) and **port** (which program). **Hostnames** are names for people; **DNS** turns them into addresses through resolvers, a hierarchy of servers and caches with a **TTL**.
- Before HTTP, the browser opens a **TCP** connection and, for HTTPS, sets up **TLS**; each step adds time.
- Applications are split into **presentation, application and data tiers**; the browser talks only to the first, and never to the database.
- **Stateless** servers keep nothing between requests, so any copy can answer; state belongs in the data tier.
- **Peer-to-peer** systems have no central server; client-server suits systems that need one owner and one truth.
- One server is limited and a **single point of failure**; scaling out behind a **load balancer** needs a stateless application tier.
- The **Network tab** shows every request's method, status, domain, type, size and timing; open it before loading the page, and disable the cache to see a first visit.

## 14. Further learning

Optional. Our lesson is complete without these.

- [MDN Web Docs: HTTP](https://developer.mozilla.org/en-US/docs/Web/HTTP) (Mozilla): an overview of HTTP messages, status codes and caching, useful from now until C04.
- [Crash Course Computer Science](https://www.youtube.com/playlist?list=PL8dPuuaLjXtNlUrzyH5r6jN9ulIgZBpdo) (PBS Digital Studios): the episodes on computer networks, the internet and the World Wide Web give a gentle visual version of this lesson's journey.
- [Tech Fundamentals](https://learn.cantrill.io/p/tech-fundamentals) (Adrian Cantrill; free with registration): DNS, networking layers and encryption in more depth, good preparation for C04.
