---
id: C01-L11
course: C01
module: C01-M4
title: How applications communicate - APIs and data exchange
level: beginner
type: hands-on
estimated_minutes: 105
prerequisites: [C01-L10]
environment: local-vm
cost: "Free"
tools: ["The Ubuntu 24.04 Desktop VM from C01-L05", "curl 8.5 (installed with apt in this lesson)", "Python 3.12 (preinstalled on Ubuntu 24.04)", "brewbase-mini v1 from labs/_shared/brewbase-mini (used here as a black box)"]
diagrams: [C01-D09]
labs: [C01-LAB11]
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# How applications communicate - APIs and data exchange

## 1. Lesson introduction

A customer at a Brewbase coffee shop taps "Flat white" on the till tablet. Half a second later the barista's screen shows the order and the stock count for milk goes down by one. Three separate programs took part: the till app, the orders service and the inventory service. None of them can see inside the others. They cooperate only because each one publishes a precise description of the messages it accepts and the answers it gives back. That description is an **API**.

Almost everything you will automate as a DevOps engineer is reached through an API: clouds create virtual machines, Kubernetes changes workloads and GitHub starts pipelines because a program sent them a request. When something breaks, the first evidence is often an API answer such as `503 Service Unavailable`, and you are expected to know what it means.

- "The deploy script says `HTTP 401`. Is the server down?" (No: section 4.8.)
- "An order shows PENDING for a minute before it becomes CONFIRMED. Is that a bug?" (Probably not: section 4.9.)

**The problem this lesson solves:** in C01-L10 you watched a browser fetch a page. Now you will talk to services directly, as scripts and pipelines do: send requests with `curl`, read the status code and JSON that come back, and judge when a service should answer at once and when it should hand work to a queue.

## 2. Prerequisites

- You can describe clients, servers, requests and responses, and you know that a server is reached by an IP address or hostname plus a port number (C01-L10).
- You have used the Network tab of browser developer tools and seen status codes such as 200 and 404 (C01-L10).
- You can open a terminal in your Ubuntu 24.04 Desktop VM and run commands such as `pwd`, `ls` and `cd` (C01-L05, C01-L07).
- You know that a service is a program that waits for connections on a port (C01-L09).

**Self-check (answer before reading on):**
1. When your browser loaded a page in C01-L10, roughly how many separate requests did it make, and why more than one?
2. What does the number after the colon in `127.0.0.1:8080` identify?
3. If a web page answers 404, did the request reach a server or not?

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** what an API is, why services expose them, and what makes an API a contract between programs.
2. **Send** GET and POST requests with `curl` using `-i`, `-X`, `-d` and `-H`, and **interpret** the HTTP method and the status code class (2xx, 3xx, 4xx, 5xx) of each answer.
3. **Read** a JSON response and **identify** its objects, arrays, keys and values, including values nested several levels deep.
4. **Compare** synchronous request/response APIs with asynchronous messaging through a queue, and **place** webhooks in that picture.
5. **Describe** how API keys and tokens are sent, and **apply** the rule never to paste a real secret into a command, chat or document.

## 4. Conceptual explanation

### 4.1 What an API is

**API** stands for **Application Programming Interface**: an *interface* (the surface where two things meet, like a wall socket) meant for *programs* rather than people, offered by an *application* that has something useful to give. An API is **the set of requests a piece of software agrees to accept, and the answers it promises to give back**. The Brewbase orders service promises, in writing, something like this:

> If you send `POST /orders` with a body like `{"item_id": 2}`, I will create an order and answer with status `201` and a body containing the new order's `id` and `status`. If the item does not exist, I will answer `400` and explain why.

That promise is a **contract**. The till app's developers code against it without reading the orders service's source. The orders team can rewrite the service, move it or change its database, and the till keeps working as long as the contract holds. Rename `item_id` to `product` without warning, and every client breaks at once.

**An analogy, then the accurate version.** A coffee shop counter is an API for the kitchen: the menu board lists what you may ask for, you order in an agreed form, and you get a predictable result or refusal without ever entering the kitchen. But a software API is exact. A barista understands "the oaty flat white"; a program receiving `{"item": "oaty flat white"}` instead of `{"item_id": 2}` simply rejects it.

APIs also exist inside one machine (the system calls from C01-L03 are an operating-system API), but in DevOps "the API" almost always means a **web API**, reached over a network, and that is the meaning in the rest of this lesson.

**Why services expose APIs:**

- **Many clients, one service.** The till, the website and the phone app all use one orders API, so the ordering rules live in one place.
- **Independent teams.** The inventory team can change its code without a meeting with the orders team, as long as the contract holds.
- **Automation.** Anything with an API can be driven by a script instead of clicks: the root of pipelines (C11) and infrastructure as code (C13).
- **Controlled access.** Clients can create an order; they cannot run arbitrary commands on the database behind it.

### 4.2 What a request and a response look like

Most web APIs are carried by **HTTP** (HyperText Transfer Protocol), which your browser used in C01-L10. Its messages are plain text with a fixed layout (C04 goes deeper).

A **URL** (Uniform Resource Locator) names what you want:

```text
http://127.0.0.1:8080/orders?status=PENDING
└┬─┘   └───┬───┘ └┬─┘└──┬──┘ └─────┬──────┘
scheme    host   port  path      query string
```

The **scheme** is `http` or `https` (encrypted, C04); the **host** is the server's IP address or name; the **port** picks the service (default 80 for http, 443 for https); the **path** names the thing you want; the optional **query string** adds `name=value` parameters joined by `&`.

A **request** is the client's message. It has a request line, headers, a blank line and an optional body:

```text
POST /orders HTTP/1.1                    ← method, path, protocol version
Host: 127.0.0.1:8080                     ← headers: one "Name: value" per line
Content-Type: application/json
Content-Length: 14
                                         ← blank line: headers end here
{"item_id": 2}                           ← body: the data being sent
```

A **response** is the server's answer, with the same overall shape:

```text
HTTP/1.0 201 Created                     ← protocol version, status code, reason phrase
Content-Type: application/json
Content-Length: 52

{"id": 1, "item": "Flat white", "status": "PENDING"}
```

**Headers** are `Name: value` facts *about* the message: the body's type (`Content-Type`), its size in bytes (`Content-Length`), who is calling (`Authorization`, section 4.8). The **body** is the data itself; GET requests normally have none.

### 4.3 HTTP methods: what the client wants to do

The first word of the request line is the **method** (sometimes called the *verb*). It tells the server what kind of action the client wants. Four methods cover most API work:

| Method | Meaning | Brewbase example | Has a request body? |
|---|---|---|---|
| **GET** | Read something; change nothing | `GET /menu` returns the menu | No |
| **POST** | Create something new, or trigger an action | `POST /orders` creates an order | Yes |
| **PUT** | Replace something that exists with the version I send | `PUT /menu/2` replaces item 2 with a new name and price | Yes |
| **DELETE** | Remove something | `DELETE /orders/41` cancels order 41 | Usually no |

You will also meet **PATCH** (change part of something) and **HEAD** (like GET but return only the headers) by name.

**Safe** methods (GET, HEAD) change nothing, so browsers and monitoring send them freely. **Idempotent** methods give the same end result whether sent once or five times: deleting order 41 twice still leaves it deleted. GET, PUT and DELETE are idempotent; **POST is not**, since sending `POST /orders` twice usually creates two orders. That is why a double-clicked "Pay now" button needs care (C26). Each path accepts only some methods; others earn a 405.

### 4.4 Status codes: what happened

Every response starts with a three-digit **status code**. The first digit is its **class**, and the class alone tells you a great deal:

| Class | Meaning | Whose problem, usually |
|---|---|---|
| **1xx** Informational | "Received, carry on" | Rarely seen by people |
| **2xx** Success | The request worked | Nobody's: all good |
| **3xx** Redirection | "What you want is somewhere else; ask there" | Nobody's, but the client must follow |
| **4xx** Client error | The server understood that the request is wrong | The caller: fix the request |
| **5xx** Server error | The request may be fine, but the server failed to handle it | The service: look at the server |

The codes you will meet most often in this course and at work:

| Code | Reason phrase | What it means in practice |
|---|---|---|
| **200** | OK | Success; the answer is in the body |
| **201** | Created | Something new was created (typical for POST) |
| **301** | Moved Permanently | It lives at the URL in the `Location` header now |
| **400** | Bad Request | Malformed request: broken JSON, missing field |
| **401** | Unauthorized | You did not prove who you are |
| **403** | Forbidden | You are known but not allowed |
| **404** | Not Found | Nothing exists at this path |
| **405** | Method Not Allowed | Path exists, method refused; `Allow` lists accepted ones |
| **500** | Internal Server Error | The service hit a bug or crashed handling the request |
| **501** | Not Implemented | The server supports this method nowhere |
| **503** | Service Unavailable | Temporarily unable: overloaded, starting, in maintenance, or a dependency is down |

Three habits follow:

1. **Read the class first.** Retrying a 4xx unchanged fails the same way; a 5xx may succeed later, and someone may need to look at the service.
2. **Any status code proves the request reached an HTTP server.** With no server listening you get no code at all, only a connection error (section 7 shows both).
3. **Read the body too.** Good APIs explain errors there, for example `{"error": "no such path"}`.

### 4.5 JSON at a glance

Both sides need a shared data format. The most common is **JSON** (JavaScript Object Notation, "jay-son"): plain text that every programming language can read and write. C06-L14 gives the full syntax; here is what you need to read API responses.

JSON has six kinds of **value**:

| Value type | Looks like | Example |
|---|---|---|
| String (text) | Characters inside **double** quotes | `"Flat white"` |
| Number | Digits, optionally a minus sign and a decimal point; no quotes | `24`, `3.5`, `-2` |
| Boolean | `true` or `false`, lowercase, no quotes | `true` |
| Null | `null`: "no value" | `null` |
| **Object** | `{ }` holding **key: value** pairs separated by commas; each key is a string | `{"city": "Northbridge"}` |
| **Array** | `[ ]` holding an ordered list of values separated by commas | `["wifi", "oat milk"]` |

The last two are the containers, and they can hold each other to any depth. Here is the shop file you will use in the lab:

```json
{
  "shop": "Brewbase Riverside",
  "open_now": true,
  "seats": 24,
  "manager": null,
  "address": {
    "street": "12 Mill Lane",
    "city": "Northbridge",
    "postcode": "NB1 4QT"
  },
  "hours": [
    {"days": "Mon-Fri", "opens": "07:00", "closes": "18:00"},
    {"days": "Sat-Sun", "opens": "08:00", "closes": "16:00"}
  ],
  "features": ["wifi", "oat milk", "outdoor seating"]
}
```

Reading it by eye:

- The whole document is one **object**; its **keys** are `shop`, `open_now`, `seats`, `manager`, `address`, `hours` and `features`.
- `shop` holds a string, `seats` a number, `open_now` a boolean, and `manager` is `null` (the key exists but has no value).
- `address` holds a nested object. We name the city with a **path**: `address.city` = `"Northbridge"`.
- `hours` holds an **array** of two objects. Positions count from **0**, so `hours[1].closes` = `"16:00"` (the weekend entry).
- `features[2]` = `"outdoor seating"`.

The dotted path is a way of *talking about* a location in JSON, not part of JSON itself; the tool `jq` (C06) uses a similar syntax. For a top-level array, such as the brewbase-mini menu, the path starts with the index: `[1].name` is the `name` of the second element.

Rules that break JSON and earn a `400 Bad Request`: single quotes (`{'item_id': 2}`), a comma after the last element (`{"item_id": 2,}`), and sending `"2"` (a string) where a number `2` is expected.

**Money in JSON.** brewbase-mini stores prices as whole cents (`"price_cents": 310`, not `3.10`), because binary fractions are not exact (`0.1 + 0.2` in C01-L01). Many payment APIs do the same.

### 4.6 REST in one page, and other API styles

**REST** (REpresentational State Transfer) is a style of HTTP API, not a product or strict standard. A REST API usually:

1. **Names things (resources) in URLs, not actions:** `/orders` is the collection, `/orders/42` one order; never `/createOrder`.
2. **Uses the method as the verb:** `GET /orders/42` reads, `DELETE /orders/42` removes, `POST /orders` adds.
3. **Returns a representation**, usually JSON, with a status code from section 4.4.
4. **Treats each request on its own (stateless, C01-L10):** everything the server needs, including who you are, travels with the request, so a load balancer can send consecutive requests to different copies of the service.

A REST-style contract for the Brewbase orders API follows. The small brewbase-mini server used in this lesson implements the first five lines; you will extend it in C01-L12.

| Request | Answer on success | Typical errors |
|---|---|---|
| `GET /healthz` | 200 `{"status": "ok"}` | none if the process is up |
| `GET /menu` | 200, array of menu items | 500 if the menu cannot be read |
| `GET /orders` | 200, array of orders | |
| `POST /orders` with `{"item_id": n}` | 201, the new order with `"status": "PENDING"` | 400 bad body or unknown item |
| `POST /menu` | (not allowed) | 405, `Allow: GET` |
| `GET /orders/{id}` | 200, one order | 404 no such order |
| `DELETE /orders/{id}` | 204 No Content (success, nothing to return) | 404, 409 if already being made |

`{id}` stands for a real number, as in `/orders/42`. **204 No Content** means success with an empty body; **409 Conflict** means the request clashes with the current state (cancelling an order already being made).

**Other styles, by name only:** **gRPC** (clients call named functions, with compact binary messages over HTTP/2; common between internal services), **GraphQL** (one endpoint; the client's query names exactly the fields it wants) and the older XML-based **SOAP**, still found in enterprise systems.

### 4.7 curl: a client for the command line

**curl** ("client for URLs") is an HTTP client for the command line: it sends one request, prints the response and exits. Engineers use it daily to test APIs and health endpoints, and a curl command is an exact, pasteable record of what was sent.

The general form is `curl [options] URL`. The four options this course asks you to know:

| Option | Long form | What it does |
|---|---|---|
| `-i` | `--include` | Show the **status line and headers** before the body |
| `-X METHOD` | `--request` | Use this method, such as `-X POST`; the default is GET |
| `-d 'DATA'` | `--data` | Send DATA as the body; on its own, `-d` switches the method to POST |
| `-H 'Name: value'` | `--header` | Add a request header, such as `-H 'Content-Type: application/json'` |

Extras used in this lesson: `-s` (silent), `-o /dev/null` (discard the body), `-w '%{http_code}\n'` (print the status code), `-I` (headers only, using HEAD) and `-L` (follow redirects). **Quoting on Linux:** wrap JSON in single quotes, `-d '{"item_id": 2}'`, so the shell leaves the inner double quotes alone; otherwise the server sees broken JSON and answers 400.

**Windows note.** In Windows PowerShell 5.1, `curl` is an alias for a different command (`Invoke-WebRequest`); type `curl.exe` there. This course runs curl inside the Ubuntu VM.

### 4.8 API keys and tokens, in outline

Reading a menu can be public; deleting servers or reading customer data cannot. An API must know **who is calling** (authentication) and **what they may do** (authorisation). C21 goes deep; the outline:

- An **API key** is a long random string that identifies your application, often sent as `X-API-Key: <key>`.
- A **token** is a credential, often short-lived, issued after you log in some other way, usually sent as `Authorization: Bearer <token>`. "Bearer" means whoever holds it may use it, like a cinema ticket.
- No or invalid credential: **401 Unauthorized**. Valid but not permitted: **403 Forbidden**. Too many requests: **429 Too Many Requests** (limits often appear in headers such as `x-ratelimit-limit`).

**The rule: never paste a real secret where other people or programs can read it**: not in commands typed at the shell (bash saves them in `~/.bash_history`), chat, tickets, screenshots, files committed to Git (C09), AI assistants or online formatter sites. Keep secrets in an environment variable or secret store and refer to them by name:

```bash
# Ubuntu 24.04 (bash). The key itself was loaded into the variable from a protected file, not typed here.
curl -H "Authorization: Bearer $BREWBASE_TOKEN" https://api.example.com/orders
```

Double quotes let the shell substitute the variable's value. If a secret leaks, **revoke it and issue a new one** (*rotate* it); deleting the message is not enough, because you cannot know who copied it.

### 4.9 Waiting or not waiting: synchronous calls and message queues

Every exchange so far has been **synchronous**: the client sends a request and **waits** for the response. That is simple and right when the client needs the answer to continue ("what is on the menu?"). When services call services, it has costs: waiting adds up along the chain, a failure downstream (inventory down) makes the caller fail too, and a burst of orders at 08:00 holds every connection open at once.

**Asynchronous messaging** separates "accept the work" from "do the work". A **message** is a small piece of data describing an event, such as `order.placed` with an order id. A **message queue** stores messages in order until a program is ready for them; the server that manages queues is a **message broker** (Brewbase uses **RabbitMQ**). The sender is the **producer**; the program that takes messages and does the work is the **consumer** or **worker**.

In Brewbase, `orders-api` saves the order as `PENDING`, publishes `order.placed` and answers `201 Created` at once. A Python `worker` later reserves stock through `inventory-api` and marks the order `CONFIRMED` (or `REJECTED`), while the customer's screen asks `GET /orders/{id}` every few seconds.

| | Synchronous request/response | Asynchronous via a queue |
|---|---|---|
| Caller waits for the work to finish | Yes | No; it gets an acknowledgement |
| Result available | In the response | Later: the client checks back (polling) or is notified |
| If the downstream service is down | The request fails | Messages wait in the queue until it recovers |
| Handling a burst | Every request needs capacity now | The queue absorbs the burst; workers catch up |
| Complexity | Low | Higher: a broker to run, statuses to track, duplicates to handle |
| Good for | Reads, quick actions, anything the user must see immediately | Slow, unreliable or bursty work: payments, e-mails, stock, reports |

The first answer is **"accepted", not "done"**. PENDING becoming CONFIRMED a second later is the design working; PENDING for twenty minutes means the queue or worker needs attention (C22, C26).

### 4.10 Webhooks: the API calls you

To learn that something happened elsewhere (a payment succeeded, code was pushed to GitHub), you could ask the other service every few seconds: **polling**, which is wasteful when events are rare and slow when they are urgent. A **webhook** reverses the direction: you register a URL on *your* system, and when the event happens **the other service sends an HTTP POST to you** with a JSON body. You are the server; they are the client.

Example: when the card payment for order 42 succeeds, the payment provider sends `POST https://brewbase.example/webhooks/payments` with `{"order_id": 42, "result": "paid"}`, and Brewbase answers `200`. Three rules (C05 builds a receiver; C11 uses Git webhooks to start pipelines): **check the sender's signature** (a header computed with a shared secret), because anyone can POST to a URL; **answer quickly** with a 2xx and queue slow work, because senders retry when they get no 2xx; and therefore **handle duplicates**, so that "order 42 paid" arriving twice does not send two receipts.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| API | The agreed set of requests a program accepts and answers it gives back | The server or program itself (the API is its contract) |
| Endpoint | One method + path combination in an API, such as `POST /orders` | The whole API, or the server's address |
| HTTP method | The action the client asks for: GET, POST, PUT, DELETE... | The path (which says *what*, not *what to do*) |
| Status code | Three-digit result of a request; first digit gives the class | The body (which explains the result in detail) |
| JSON | Text format of objects, arrays, strings, numbers, booleans and null | JavaScript (JSON is only a data format) |
| REST | A style of HTTP API: resources in URLs, methods as verbs, stateless requests | Any HTTP API (not all follow REST) |
| Idempotent | Repeating the request leaves the same end result | Safe (changes nothing at all) |
| API key / token | A secret string sent in a header to prove identity | A password typed by a person |
| Message queue | A store that holds messages until a consumer processes them | A database (a queue is for work in transit) |
| Webhook | An HTTP request another system sends to your URL when an event happens | Polling (you asking repeatedly) |

## 5. Architecture and working principles

Diagram C01-D09 builds the same action, "order a flat white", both ways from section 4.9, using Brewbase's components.

```mermaid
%% C01-D09 Synchronous API call vs message queue
sequenceDiagram
    autonumber
    participant W as web (customer's browser)
    participant O as orders-api
    participant I as inventory-api
    participant Q as queue (RabbitMQ)
    participant K as worker

    rect rgba(128, 128, 128, 0.12)
    Note over W,I: A. Synchronous request/response: every caller waits for the next
    W->>O: POST /orders {"item_id": 2}
    O->>I: POST /reservations
    Note right of I: customer waits while stock is checked
    I-->>O: 201 Created (stock reserved)
    O-->>W: 201 Created {"id": 41, "status": "CONFIRMED"}
    end

    rect rgba(128, 128, 128, 0.12)
    Note over W,K: B. Asynchronous messaging: the queue holds the work until a worker is ready
    W->>O: POST /orders {"item_id": 2}
    O->>Q: publish order.placed (id 42)
    O-->>W: 201 Created {"id": 42, "status": "PENDING"}
    Q->>K: deliver order.placed when the worker is free
    K->>I: POST /reservations
    I-->>K: 201 Created
    K->>O: set order 42 to CONFIRMED
    W->>O: GET /orders/42
    O-->>W: 200 OK {"id": 42, "status": "CONFIRMED"}
    end
```

*Figure C01-D09: a synchronous API call compared with the same work handed to a message queue. Solid arrows are requests or messages; dashed arrows are responses. The numbers follow the order of events.*

**Part A, synchronous (steps 1-4):**

1. The browser sends `POST /orders` and waits.
2. `orders-api` must reserve stock first, so it calls `inventory-api` and waits too.
3. `inventory-api` answers 201: stock reserved.
4. Only then does the browser get its answer, already CONFIRMED. Had steps 2-3 been slow or failed, the customer would have waited or seen an error.

**Part B, asynchronous (steps 5-13):**

5. The browser sends the same `POST /orders`.
6. `orders-api` saves the order (in PostgreSQL, not drawn) and publishes `order.placed` to the queue, which takes milliseconds.
7. `orders-api` answers 201 at once with status PENDING; the customer is free.
8. The queue delivers the message when the worker is ready; if the worker is busy or restarting, the message waits.
9-11. The worker reserves stock with a normal synchronous call (real systems mix both styles) and records order 42 as CONFIRMED.
12-13. The browser polls `GET /orders/42` and now sees CONFIRMED.

*Alt text: Two ways Brewbase can handle a new order. In the synchronous version the orders API calls the inventory API and the customer waits until both have answered; in the queued version the orders API saves the order, drops an order.placed message on a queue and answers 201 at once, while a worker takes the message later, reserves stock and updates the order, and the web front end checks the status with GET requests.*

**Working principles:** every arrow is a contract (the `order.placed` message format is one too, carried by a queue instead of HTTP); the choice is made per interaction, not per system (the menu stays synchronous); asynchronous work is not less work, it changes *who waits* and *what happens when something is down*; and a webhook from a payment provider is simply an outside producer, often turned into a queue message for a worker.

## 6. Real-world engineering examples

**One API, three front ends.** A café chain launches a phone app a year after its website. Because the website already used a documented orders API, the mobile team builds against the same endpoints and ships in weeks. The one change, a new optional field `pickup_time`, is ignored by old clients, so the contract stays compatible. When a breaking change is unavoidable, teams publish it under a new version path (`/v2/orders`) and keep `/v1` running for a while.

**Reading the class during an incident.** At 07:55 an on-call engineer is paged: the ordering app shows "Something went wrong". Running `curl -i` against the orders API's health endpoint returns `503 Service Unavailable` with the body `{"status": "database unreachable"}`. Within a minute the engineer knows that the network path works (a status code came back), the orders process is running (it answered), and the fault lies with its database. `curl: (7) Failed to connect` would instead have pointed at the process or port. C01-L18 turns this into a layer-by-layer method.

**A queue absorbing a rush.** A ticketing team sells concert seats: 50,000 people press "buy" in the first two minutes, but the payment provider accepts about 100 payments per second, so the backlog takes about 500 seconds (over 8 minutes) to clear. By putting each purchase on a queue and answering "your order is being processed", the site stays responsive and workers feed payments to the provider at the rate it allows. Customers see "pending" for a few minutes instead of error pages.

## 7. Technical demonstration

Everything below runs **inside your Ubuntu 24.04 Desktop VM** in the Terminal application. Outputs were produced with this course's files; your dates, times and some version numbers will differ.

**Step 1: make sure curl is installed.**

```bash
# Ubuntu 24.04
curl --version
```

```text
curl 8.5.0 (x86_64-pc-linux-gnu) libcurl/8.5.0 OpenSSL/3.0.13 ...
```

If you see `Command 'curl' not found` instead, install it. `sudo` runs a command with administrator rights and asks for your password; `apt` is Ubuntu's package manager (C02-L09):

```bash
# Ubuntu 24.04
sudo apt update
sudo apt install -y curl
```

**Step 2: serve a JSON file.** Python ships with a tiny web server, `http.server`, that serves the files in a folder. It is fine for practice and must never face the internet.

```bash
# Ubuntu 24.04, terminal 1
mkdir -p ~/api-demo && cd ~/api-demo
printf '{"shop": "Brewbase Harbour", "open_now": true, "queue_length": 3}\n' > status.json
python3 -m http.server 8000 --bind 127.0.0.1
```

```text
Serving HTTP on 127.0.0.1 port 8000 (http://127.0.0.1:8000/) ...
```

`8000` is the port; `--bind 127.0.0.1` means only programs inside this VM can connect (C01-L12 explains listening addresses). The command keeps running: it is now a server. Open a **second terminal** (Ctrl+Shift+T) for the client.

**Step 3: GET with headers, then a missing file.**

```bash
# Ubuntu 24.04, terminal 2
curl -i http://127.0.0.1:8000/status.json
curl -s http://127.0.0.1:8000/status.json | python3 -m json.tool
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8000/menu.json
```

```text
HTTP/1.0 200 OK
Server: SimpleHTTP/0.6 Python/3.12.3
Date: Thu, 12 Nov 2026 09:15:02 GMT
Content-type: application/json
Content-Length: 66
Last-Modified: Thu, 12 Nov 2026 09:14:40 GMT

{"shop": "Brewbase Harbour", "open_now": true, "queue_length": 3}
{
    "shop": "Brewbase Harbour",
    "open_now": true,
    "queue_length": 3
}
404
```

- `HTTP/1.0 200 OK`: Python's simple servers answer in the older HTTP version. Header names ignore case (`Content-type` = `Content-Type`).
- `Content-Length: 66`: 65 plain-text characters plus a newline, one byte each (C01-L01).
- `|` (pipe) feeds curl's output to `python3 -m json.tool`, which indents JSON and complains clearly if it is not JSON.
- `-o /dev/null -w '%{http_code}\n'` prints only the status: the usual way to test a status in a script.
- Terminal 1 logs each request, such as `"GET /status.json HTTP/1.1" 200 -`.

**Step 4: talk to an API that accepts orders.** brewbase-mini is the small orders service you will open up in C01-L12; today you use it from the outside, as any client would. Copy the course `labs` folder into your VM as `~/c01-labs` (the lab README explains how), then in a **third terminal**:

```bash
# Ubuntu 24.04, terminal 3
BREWBASE_HOST=127.0.0.1 python3 ~/c01-labs/_shared/brewbase-mini/v1/brewbase_mini.py
```

```text
brewbase-mini listening on http://127.0.0.1:8080
```

`BREWBASE_HOST=127.0.0.1` sets an environment variable (C01-L09) for this one command; the server reads it to decide where to listen. Now, in terminal 2:

```bash
# Ubuntu 24.04, terminal 2
curl -i -X POST -H 'Content-Type: application/json' -d '{"item_id": 2}' http://127.0.0.1:8080/orders
```

```text
HTTP/1.0 201 Created
Server: BaseHTTP/0.6 Python/3.12.3
Date: Thu, 12 Nov 2026 09:17:31 GMT
Content-Type: application/json
Content-Length: 52

{"id": 1, "item": "Flat white", "status": "PENDING"}
```

`-d` alone would already switch curl to POST; `-X POST` makes the intent obvious. The `Content-Type` header labels the body as JSON (brewbase-mini is lenient, most APIs are not). Run the command again and you get `"id": 2`: POST is not idempotent. Now produce errors on purpose:

```bash
# Ubuntu 24.04, terminal 2
curl -i -X POST http://127.0.0.1:8080/menu
curl -s -w '  <- %{http_code}\n' -X POST -d 'two flat whites please' http://127.0.0.1:8080/orders
curl -s -o /dev/null -w '%{http_code}\n' -X DELETE http://127.0.0.1:8080/orders/1
```

```text
HTTP/1.0 405 Method Not Allowed
Server: BaseHTTP/0.6 Python/3.12.3
Date: Thu, 12 Nov 2026 09:18:02 GMT
Content-Type: application/json
Content-Length: 39
Allow: GET

{"error": "this path only accepts GET"}
{"error": "send JSON like {\"item_id\": 1} with an id from /menu"}  <- 400
501
```

- **405**: `/menu` exists but is read-only, and `Allow: GET` says so.
- **400**: the body is English, not JSON. (`\"` is how JSON writes a quote inside a string.)
- **501**: brewbase-mini has no DELETE handler anywhere, so Python's server framework answers "Not Implemented" itself. A 405 is the application refusing a method on one path; a 501 is the server not supporting the method at all.

**Step 5: an error code versus no answer.** Press **Ctrl+C** in terminal 3 to stop brewbase-mini, then:

```bash
# Ubuntu 24.04, terminal 2
curl -i http://127.0.0.1:8080/menu
echo "curl exit code: $?"
```

```text
curl: (7) Failed to connect to 127.0.0.1 port 8080 after 0 ms: Couldn't connect to server
curl exit code: 7
```

No status code this time: nothing listens on port 8080, so the operating system refused the connection and curl reports its own error number (`7` could not connect, `6` could not resolve the hostname, `28` timed out). The wording varies a little between curl versions; the number does not.

**Step 6 (optional, needs internet): a redirect and a refusal from a public API.**

```bash
# Ubuntu 24.04, terminal 2
curl -s -I http://github.com | head -n 3
curl -s -X DELETE https://api.github.com/repos/python/cpython
```

```text
HTTP/1.1 301 Moved Permanently
Content-Length: 0
Location: https://github.com/
{
  "message": "Requires authentication",
  "documentation_url": "https://docs.github.com/rest",
  "status": "401"
}
```

The 301's `Location` header sends plain `http://` to `https://` (`-L` would follow it). The DELETE reaches a healthy server but carries no token, so it gets 401. GitHub limits unauthenticated clients to a small number of requests per hour (the `x-ratelimit-limit` response header shows the current limit), so don't run these in a loop.

Stop the static server with **Ctrl+C** in terminal 1 and remove the folder with `rm -r ~/api-demo`.

## 8. Hands-on lab

The full lab is in [`../labs/LAB11_Talk_To_An_API_With_Curl/README.md`](../labs/LAB11_Talk_To_An_API_With_Curl/README.md). Summary:

- **Objective:** send at least five requests with curl to two local services, trigger and explain 200, 404 and 405 responses, read nested JSON fields by eye, and record each request in a log that a script checks.
- **Environment and cost:** your Ubuntu 24.04 Desktop VM (tier `local-vm`); free; about 40 minutes. A public API is optional.
- **You will:** run `setup.sh`, which starts a static JSON server (`python3 -m http.server` on port 8000) and brewbase-mini (port 8080) inside the VM; send GET and POST requests; fill in `~/c01-lab11/requests.txt` with method, URL, data, status and one field you read from each response.
- **Validation:** `bash check.sh` replays every local request you recorded and confirms the status codes and values. `bash cleanup.sh` stops both servers and removes the lab folder.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `curl: (7) Failed to connect` | Nothing listens on that address and port: server stopped, or wrong port | Check the server's terminal and the port in its start-up message |
| `curl: (6) Could not resolve host` | Hostname misspelt, or no DNS/internet in the VM | Check spelling; use `127.0.0.1` for local services; check the VM network (C01-L06) |
| `curl: (28) ... timed out` | Packets dropped on the way (firewall, wrong IP, network down) | A network problem, not an application one: confirm the address first |
| 404 for a URL you are sure exists | Typo, wrong case (`/Menu`), trailing slash, or a different server answered | Compare the path character by character; read the `Server` header |
| 405 | Right path, wrong method | Read the `Allow` header |
| 400 | Invalid JSON, missing field, number sent as a string | Single-quote the JSON; validate with `python3 -m json.tool` |
| 401 or 403 | Missing, expired or insufficient credentials | `echo ${#BREWBASE_TOKEN}` shows the token's length without revealing it; request the right permission |
| 5xx | The service failed on a valid request | Retry later; report the exact time and request to the owner; read the service's logs |
| Empty output, but `-i` shows `301` | Redirects have no body | Add `-L` |
| `OSError: [Errno 98] Address already in use` when starting a server | Another program, often a copy you forgot, holds the port | Stop it with Ctrl+C in its terminal, or choose another port |
| `Expecting value: line 1 column 1 (char 0)` from `json.tool` | The body was empty or an HTML error page | Repeat with `-i`; check status and `Content-Type` |

**A debugging routine for any API call:** (1) Did a status code come back? If not, it is a connection problem: address, port, network or a stopped server. (2) 4xx: fix the request; 5xx: look at the server. (3) Read the body. (4) Check `Content-Type` and `Server` with `-i`: are you talking to the program you think you are?

**Security mistakes:** real tokens in commands or tickets; `curl -k` "to make it work" (it disables HTTPS certificate checks, C04); `python3 -m http.server` on an internet-facing machine, which publishes every file in the folder.

## 10. Best practices

- **Treat an API as a promise:** add fields rather than renaming or removing them; version breaking changes (`/v2/...`).
- **Check the status before using the body.** In scripts, `curl -sS -f` exits non-zero on 4xx and 5xx (C06).
- **Always set a timeout** when one program calls another (`curl --max-time 5`); a call without one can hang forever.
- **Give every service a cheap health endpoint** such as `/healthz`; load balancers and monitoring rely on it (C01-L17).
- **Make writes safe to retry:** PUT and DELETE are idempotent; for POST, accept a client-chosen request id so duplicates can be spotted (C26).
- **Answer fast, queue slow or unreliable work.**
- **Keep secrets out of commands and code**, use placeholders in examples, and rotate immediately after a leak.
- **Put exact curl commands (without secrets) in tickets and runbooks**, so others can reproduce what you saw.

## 11. Knowledge check

1. **(Multiple choice)** A deploy script receives `HTTP 503` from the orders API. Which statement is most accurate?
   a) The script's request was malformed and must be fixed b) Nothing is listening on the orders API's port c) The request reached a server, which reports that the service cannot handle requests right now d) The script lacks a valid token
2. **(Multiple choice)** Which pair of curl options shows the response headers and sends a JSON body?
   a) `-I` and `-H` b) `-i` and `-d` c) `-X` and `-o` d) `-s` and `-w`
3. **(Conceptual)** In your own words, explain why an API is described as a *contract*, and give one example of a change to the brewbase-mini orders API that would break its clients and one that would not.
4. **(Practical)** Using the shop JSON in section 4.5, write the path and the value for: (a) the postcode, (b) the opening time on weekdays, (c) the first feature. Then state the JSON type of `seats`, `manager` and `hours`.
5. **(Practical)** Write one curl command, for Ubuntu, that creates an order for menu item 3 on a brewbase-mini server at `127.0.0.1:8080` and shows the status line and headers in the output. What status code do you expect?
6. **(Scenario)** You run `curl -i -X POST http://127.0.0.1:8080/menu` and get `405 Method Not Allowed` with `Allow: GET`. A colleague running `curl -i -X DELETE http://127.0.0.1:8080/menu` gets `501`. Explain the difference between the two answers.
7. **(Scenario)** Brewbase wants to e-mail a receipt after each order. Sending an e-mail through the provider takes 2-4 seconds and the provider is sometimes unavailable for a few minutes. Should `orders-api` send the e-mail synchronously before answering `POST /orders`, or use the queue? Justify with two reasons, and name one new problem your choice introduces.
8. **(Conceptual)** What is the difference between polling and a webhook? Give one reason a webhook receiver should answer quickly.
9. **(Scenario)** A teammate asks you to debug an integration and pastes this into the team chat: `curl -H "Authorization: Bearer 9f3c...(full token)..." https://api.example.com/orders`. List the steps you take, in order.

Answers with explanations: [`../exercises/L11_answers.md`](../exercises/L11_answers.md)

## 12. Practical assignment

**Document an API from the outside.** The Brewbase shop-floor team wants a one-page "API card" for brewbase-mini. Nobody has written one, so you will discover the contract by sending requests, as engineers do with undocumented services.

**Requirements:**

1. Start brewbase-mini in your VM as in section 7, step 4. Do not read its source code yet (that is C01-L12).
2. Send requests that reveal its behaviour, and record at least **eight** of them in a table with columns *Method*, *Path*, *Body sent*, *Status*, *What the response means*. Your table must include at least one example of each status class 2xx and 4xx, a 201, a 405, a 400 and a 501.
3. From your table, write the **contract**: a list of endpoints (method + path), what each expects and what it returns on success and on error.
4. For one menu item in the `GET /menu` response, write the JSON path and value of its name and price, and convert the price to a normal money amount.
5. Write a short paragraph (4-6 sentences) recommending whether a future "notify the barista's screen" feature should be synchronous or go through a queue, using the comparison in section 4.9.
6. Include one curl example that would call a protected version of this API with a token, using a placeholder variable, not a real value.

**Acceptance criteria:**

- The table has at least eight rows, every row shows a curl command or method/path/body that reproduces it, and every status code in the table matches what the server really returns.
- The contract lists at least four endpoints with success and error behaviour, and contains no endpoint the server does not have.
- The JSON path is written in the dotted/indexed notation from section 4.5 and the money conversion is correct.
- The recommendation names at least two trade-offs from section 4.9.
- No real secret appears anywhere; the token example uses a variable such as `$BREWBASE_TOKEN`.

Hints (open only after a real attempt): [`../exercises/L11_hints.md`](../exercises/L11_hints.md) · Reference solution (open last): [`../exercises/L11_solution.md`](../exercises/L11_solution.md)

## 13. Lesson summary

- An **API** is the contract a program offers: the requests it accepts and the answers it returns. Clients depend on the contract, not the code.
- Requests have a **method**, a **URL**, **headers** and an optional **body**; responses have a **status code**, headers and a body.
- **GET** reads, **POST** creates, **PUT** replaces, **DELETE** removes. GET, PUT and DELETE are idempotent; POST is not.
- **Status classes**: 2xx success, 3xx go elsewhere, 4xx fix your request, 5xx the server failed. Any status code proves the request reached an HTTP server; a connection error proves it did not.
- **JSON** is built from objects `{}` with keys and values, arrays `[]`, strings, numbers, booleans and null; paths such as `hours[1].closes` name nested values.
- **curl** `-i`, `-X`, `-d` and `-H` are enough to test most APIs from the command line.
- **API keys and tokens** travel in headers; never paste real ones anywhere shared; rotate any secret that leaks.
- **Synchronous** calls make the caller wait; **queues** let a service accept work immediately and process it later, at the cost of extra moving parts. **Webhooks** are API calls another system makes to you when an event happens.

## 14. Further learning

Optional. Our lesson is complete without these.

- [MDN Web Docs: HTTP](https://developer.mozilla.org/en-US/docs/Web/HTTP) (Mozilla): reference pages for every HTTP method, status code and header mentioned here.
- [Red Hat Topics](https://www.redhat.com/en/topics) (Red Hat): short plain-language explainers, including what APIs are and how microservices use them.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the shell and data-wrangling lectures make you faster with curl, pipes and text output.
