# C01-LAB10 Watch a web page load

> Lesson: [C01-L10 Client-server architecture - following a request](../../lessons/L10_Client_Server_Architecture_Following_A_Request.md) · Tier: `browser` · Cost: free · About 40 minutes · Status: draft

## Objective

Use your browser's developer tools to record everything that happens when two pages load: a tiny site you serve yourself, where you know every file, and a real news site, where you don't. For each page, count the requests, domains, status codes, content types and bytes transferred; find the slowest request; and draw a labelled sketch of the request flow for one of them.

## Environment and cost

A current desktop browser on your host computer (Chrome, Edge, Firefox or Safari), and Firefox plus Python 3 in your Ubuntu 24.04 VM for the local site. Free. You only read public pages; nothing is installed on the host.

## Prerequisites

- C01-L10 read, especially sections 4.2 (a page is many requests), 4.6 (tiers) and 4.10 (the Network tab).
- You can open a terminal in the VM and copy and paste a block of commands (C01-L09).

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| Firefox | The version shipped with Ubuntu 24.04 (snap), current release | In the VM, for Part A |
| Python | 3.12 (Ubuntu 24.04's `python3`) | `python3 -m http.server` serves the local site |
| Host browser | Current Chrome, Edge, Firefox or Safari | Part B; any one is fine |

Developer tools change a little between browser versions: if a column or checkbox below has a slightly different name, look for the closest match.

## What you will build (sketch)

```text
Part A (inside the VM)                         Part B (on the host)
┌─────────────────────────────────────┐        ┌──────────────────────────────────────────┐
│ Firefox ── GET ──► 127.0.0.1:8000   │        │ Browser ──► DNS ──► news site web server │
│ Network tab         python3 -m      │        │    │                 image servers, CDNs │
│ (you record)        http.server     │        │    └──────► third parties: ads, fonts,   │
│                     ~/c01-lab10-site│        │             analytics, video ...         │
└─────────────────────────────────────┘        └──────────────────────────────────────────┘
```

## Steps

Prepare this table in a note or spreadsheet; you fill one column per page.

| Measurement | Part A: local site | Part B: news site |
|---|---|---|
| URL and browser used | | |
| Number of requests (cache disabled) | | |
| Number of different domains | | |
| Status codes seen, with a count for each | | |
| Total transferred | | |
| Number of requests by type: HTML/document, CSS, scripts, images, fonts, fetch/XHR (JSON) | | |
| Slowest request: name, domain, time | | |
| Finish / DOMContentLoaded / Load times | | |
| Number of requests on a second load with the cache enabled, and how many were 304 or cached | | |

### Part A: a site where you know every file (Ubuntu VM)

**A1. Create the site.** In a terminal in the VM, paste the block from C01-L10 section 7.2 that creates `~/c01-lab10-site` with five files, or check it is still there:

```bash
# Ubuntu 24.04
ls -l ~/c01-lab10-site
```

```text
total 20
-rw-rw-r-- 1 you you 217 Nov 12 10:14 app.js
-rw-rw-r-- 1 you you 217 Nov 12 10:14 cup.svg
-rw-rw-r-- 1 you you 358 Nov 12 10:14 index.html
-rw-rw-r-- 1 you you  83 Nov 12 10:14 specials.json
-rw-rw-r-- 1 you you  92 Nov 12 10:14 style.css
```

(Your user name and times differ.) **Before you load anything, predict:** how many requests will the browser make, and of which types? Write the prediction next to your table.

**A2. Start the server.**

```bash
# Ubuntu 24.04
cd ~/c01-lab10-site
python3 -m http.server 8000 --bind 127.0.0.1
```

```text
Serving HTTP on 127.0.0.1 port 8000 (http://127.0.0.1:8000/) ...
```

**Why:** this terminal now runs a web server on port 8000 of the VM's loopback address. Each request it receives appears as a log line here.

**A3. Record a first visit.** Open Firefox in the VM, press **Ctrl+Shift+E** (Network panel), tick **Disable Cache**, and load `http://127.0.0.1:8000/`. Fill the Part A column. Click a row to see its **Headers** and **Timings** tabs; right-click the column headers to add **Domain** if it is hidden.

**Expected:** one document, one stylesheet, one image (`cup.svg`), one script (`app.js`) and one JSON request for `specials.json` whose **Initiator** is `app.js`, all status 200, one domain (`127.0.0.1:8000`). The terminal log also shows `GET /favicon.ico ... 404`: the browser looked for a tab icon by itself. Compare with your prediction.

**A4. Record a repeat visit.** Untick **Disable Cache** and reload (F5). Note which rows now show **304** or "cached" and how the transferred total changes. Then stop the server with **Ctrl+C**.

**Why:** you can account for every row here, because you wrote every file. This is the reference you will compare the news site against.

### Part B: a real news site (host computer)

**B1.** On your host, open a new browser window, open the Network tab (F12 or Ctrl+Shift+I on Windows and Linux, Cmd+Option+I on macOS; Safari first needs **Settings → Advanced → Show features for web developers**), tick **Disable cache**, and load the front page of a news site of your choice. Do this **logged out** (a private window works).

**B2.** Wait until the request count stops growing for a few seconds, then fill the Part B column. The bottom bar gives the request count, transferred total and timings. For domains, sort by the **Domain** column (add it if hidden) and count distinct names, or estimate if there are very many and say so.

**B3. Classify.** Use the type filter buttons (Doc, CSS, JS, Img, Font, Fetch/XHR) to count each type. Find at least one request of each of: HTML, image, script, JSON. For the JSON one, click it and look at the **Response** (or **Preview**) tab: what data is it?

**B4. Find the slowest request.** Sort by **Time** (or Duration). Note its name and domain. Is it served by the news organisation itself or by a third party? Look at its **Timings** tab: which phase (DNS, Connecting, TLS, Waiting, Receiving) took longest?

**B5. Look for failures.** Filter or sort by **Status**. Any 4xx or 5xx? Note them; they are common on large sites and usually harmless to the reader.

**Expected (varies widely):** a news front page typically makes dozens to a few hundred requests to tens of domains, with images and scripts dominating, and transfers anywhere from about 1 MB to well over 10 MB. Several requests return JSON fetched by scripts, and much of the traffic goes to third-party domains for advertising, analytics, fonts or video.

### Part C: draw the request flow

Choose one of the two pages and draw (paper and phone photo, a drawing tool, or a text diagram) the request flow, in the style of figure C01-D08. It must have **at least five labelled components**, including:

- the browser (client),
- the DNS resolver,
- the site's own web server,
- at least two other components you have evidence for (an image server or CDN domain, a third-party domain, an API that returns JSON, and the application or data tier behind it, marked as "inferred: not visible in the browser").

Label each arrow with one real example request from your recording (method and path, or file name).

## Validation

This lab uses your own browser and the sites you choose, so it is checked by you against this list:

- [ ] Both columns of the table are complete, including status-code counts and the transferred total with its unit.
- [ ] Part A's request list matches the five files (plus the browser's own icon request), and you can explain each row.
- [ ] For Part B you identified at least one HTML, one image, one script and one JSON request, and stated what the JSON contained.
- [ ] You named the slowest request, its domain, whether it is first- or third-party, and its longest timing phase.
- [ ] The repeat-visit row shows fewer bytes transferred than the first visit, and you explained why (304 / cache).
- [ ] Your sketch has at least five labelled components, shows DNS, and marks any component you inferred but could not see.

Compare your results with section 4.10 of the lesson and with the troubleshooting table below.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| The Network panel is empty | It was opened after the page loaded | Keep it open and reload |
| The request count keeps rising for minutes | The site keeps loading ads, video or live updates | Use the count when **Load** has fired, or stop after 30 seconds and say so |
| Firefox in the VM: "Unable to connect" to `127.0.0.1:8000` | The server is not running (Ctrl+C pressed, terminal closed) or a different port | Start it again in `~/c01-lab10-site` |
| A directory listing appears instead of the page | The server was started in the wrong folder | Stop it, `cd ~/c01-lab10-site`, start again |
| `OSError: [Errno 98] Address already in use` | Something already listens on port 8000 (for example a server left from C01-L11) | Stop that one, or use `python3 -m http.server 8001 --bind 127.0.0.1` and browse port 8001 |
| Safari has no developer menu | Developer features are off | Settings → Advanced → Show features for web developers |
| A page shows a cookie-consent pop-up first | Consent banners load before the rest | Record the requests anyway; note in your table that you had not accepted cookies |
| Your counts differ from a classmate's on the same site | Different browsers, extensions (ad blockers), regions, times and cache states | Expected; record your conditions (browser, extensions, cache disabled or not) |

## Cleanup

Stop the server with **Ctrl+C** if it is still running. Keep `~/c01-lab10-site` if you want to experiment further, or remove it:

```bash
# Ubuntu 24.04
rm -r ~/c01-lab10-site
```

Close the developer tools; **Disable cache** only applies while they are open, so normal browsing is unaffected.

## Stretch goals

- Add a sixth file to the local site, for example a second image referenced in `index.html`, predict the new request count, and confirm it.
- On the news site, block the slowest third-party domain (Chrome and Edge: right-click the request → **Block request domain**), reload, and compare the Load time.
- Repeat Part B on a very simple site (for example a single-page personal site or documentation page) and compare the two columns.
