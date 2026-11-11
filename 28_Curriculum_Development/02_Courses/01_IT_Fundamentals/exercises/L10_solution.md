# C01-L10 Practical assignment: reference solution

Open only after you have a complete answer of your own. All totals below were checked with a short Python calculation over the table.

## 1. Summary of the recording

- **Requests:** 13 (11 during page load, 2 after the click on **Order**).
- **Domains:** 4.

| Domain | Requests | Transferred |
|---|---|---|
| shop.brewbase.example | 7 (#1, 2, 3, 4, 8, 12, 13) | 207.5 kB |
| img.brewbase.example | 3 (#9, 10, 11) | 181.0 kB |
| stats.visitcount.example | 1 (#7) | 46.8 kB |
| fonts.typeface.example | 2 (#5, 6) | 39.1 kB |
| **Total** | **13** | **474.4 kB** |

- **Types:** image 4 (#4, 9, 10, 11), fetch/JSON 3 (#8, 12, 13), stylesheet 2 (#2, 5), script 2 (#3, 7), document 1 (#1), font 1 (#6).
- **Status codes:** `200` OK (10 requests); `201` Created (#12: the order was created); `304` Not Modified (#4: the browser's cached logo was still valid, so only headers were sent); `404` Not Found (#11: the croissant photo does not exist on the image server).

## 2. Who answered, and which tier

| # | First- or third-party | Tier |
|---|---|---|
| 1-4 | Brewbase (shop web server) | Presentation: static page and files |
| 5-6 | Third party (font provider) | Presentation, but someone else's server |
| 7 | Third party (visitor statistics) | Presentation (a script the page runs), someone else's server |
| 8, 12, 13 | Brewbase (shop web server, forwarding to the orders API) | Application tier, which reads and writes the data tier |
| 9-11 | Brewbase (image server) | Presentation: static images |

**Invisible tier:** the **data tier** (Brewbase's PostgreSQL database). Requests 8, 12 and 13 needed it (the menu, saving the order, reading its status), but only the orders API talks to the database, on the server side; the browser never connects to it, so it cannot appear in the browser's recording. (The DNS lookups are also not rows in this export: the browser shows them only as a phase inside a request's timing.)

## 3. Timing and the missing photo

End time = start + duration. Before the click:

| # | 1 | 2 | 3 | 4 | 5 | 6 | **7** | 8 | 9 | 10 | 11 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Ends at (ms) | 120 | 175 | 340 | 165 | 227 | 370 | **1,982** | 430 | 600 | 595 | 480 |

- (a) **Request 7, `collect.js` from stats.visitcount.example, finishes last, at 1,982 ms** (132 + 1,850).
- (b) Without it, the last request (#9, `flat-white.jpg`) finishes at **600 ms**. One third-party script accounts for about 1.4 seconds of the time the page is still loading; everything Brewbase serves itself is finished by 0.6 s.
- (c) **The missing photo is request 11: `GET /menu/almond-croissant.jpg` returned `404 Not Found`** from img.brewbase.example. The page asks for an image file that is not on the image server (never uploaded, renamed, or the page's reference is wrong). The browser and network are fine.

## 4. Sketch (text version)

```text
                         ┌──────────────┐
                ┌───────►│ DNS resolver │  one lookup per new domain
                │        └──────────────┘
┌──────────┐    │   GET /order, /assets/*, /api/*   ┌─────────────────────────┐  /api/*  ┌────────────┐  SQL  ┌────────────┐
│ Browser  ├────┼──────────────────────────────────►│ shop.brewbase.example   ├─────────►│ Orders API ├──────►│ PostgreSQL │
│ (client) │    │                                   │ web server (presentation)│         │ (app tier) │       │ (data tier)│
└──────────┘    │   GET /menu/*.jpg                 └─────────────────────────┘          └────────────┘       └────────────┘
                ├──────────────────────────────────►  img.brewbase.example (image server; 404 for croissant)
                ├──────────────────────────────────►  fonts.typeface.example (third party: font CSS + file)
                └──────────────────────────────────►  stats.visitcount.example (third party: collect.js, 1,850 ms)
```

Eight components: browser, DNS resolver, shop web server, orders API, PostgreSQL, image server, font provider, statistics provider.

## 5. Recommendation (example)

> The order page itself is fast: everything Brewbase sends has arrived about 0.6 seconds after the customer opens it. What makes it feel slow is a visitor-statistics script from another company, visitcount, which takes almost 2 seconds to arrive and keeps the browser busy until then. We should load that script so that it cannot hold up the page, or drop it if we do not need it. Separately, the almond croissant photo is missing because the file `almond-croissant.jpg` is not on our image server (the server answers "not found"); it needs to be uploaded or the menu entry corrected.

## Marking notes

- Counts must be exact; accept a total from 473.9 to 474.9 kB (rounding). A learner who sums only the 11 page-load requests (473.3 kB) and says so is also correct.
- Accept "presentation tier" or "third party" for #5-7 as long as the learner says the server is not Brewbase's.
- The sketch passes with any six correct components, provided DNS is present and the database is reached only through the application tier. A database arrow from the browser fails criterion 4.
- The recommendation must name request 7's provider (or `collect.js`) and the missing `almond-croissant.jpg`; "the server is slow" without evidence fails.
