# C01-L10 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: counting without mistakes</summary>

Copy the table into a spreadsheet, or tick each row on paper as you count it. Count rows per domain first (there are only a few distinct domains), then per type. For the total, add the Transferred column once, keeping one decimal place, and check that your per-domain subtotals add up to the same number.
</details>

<details><summary>Hint 2: first-party or third-party?</summary>

Brewbase's own servers all have names ending in `brewbase.example`. Anything else is a third party: another organisation's server that the page depends on. Look at what each third-party file is (a font, a script called `collect.js`) and guess its purpose.
</details>

<details><summary>Hint 3: which tier answered?</summary>

Static files (HTML, CSS, JavaScript, images, fonts) are the presentation tier: a web server or image server simply hands them out. Paths under `/api/` return JSON produced by program code: that is the application tier, reached through the web server. Ask yourself what the application tier needed in order to answer `/api/menu` and `/api/orders`, and why that component can never appear as a row in a browser's recording.
</details>

<details><summary>Hint 4: when does a request finish?</summary>

End time = start + duration. Work it out for requests 1 to 11 (the ones before the click) and take the largest. Then repeat without the largest one. Compare the two answers: how much of the page's loading time does that one request account for, and whose server is it on?
</details>

<details><summary>Hint 5: the missing photo</summary>

Look for a status code in the 4xx class among the images. Which file is it, and what does that code mean? Is the problem in the browser, in the web page's code, or on the image server?
</details>

<details><summary>Hint 6: the sketch</summary>

Start with the browser on the left. Add the DNS resolver it must ask before contacting each domain. Then one box per server the browser talks to (four domains here). Behind the main web server, add the application tier, and behind that the database. Label each arrow with an example request (for example `GET /api/menu`).
</details>
