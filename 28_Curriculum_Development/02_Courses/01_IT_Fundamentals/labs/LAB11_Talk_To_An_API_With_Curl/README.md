# C01-LAB11 Talk to an API with curl

> Lesson: [C01-L11 How applications communicate - APIs and data exchange](../../lessons/L11_How_Applications_Communicate_APIs_And_Data_Exchange.md) · Tier: `local-vm` · Cost: free · About 40 minutes · Status: draft

## Objective

Use curl inside your Ubuntu VM to talk to two local services: a folder of JSON files served by `python3 -m http.server`, and the brewbase-mini orders API. Trigger and explain 200, 404 and 405 responses, read nested JSON fields by eye, and record five requests in a request log that a check script verifies by replaying them.

## Environment and cost

- Your Ubuntu 24.04 Desktop VM from C01-L05, with internet access for installing curl (and for the optional public API step).
- Free. Everything runs inside the VM; both servers listen only on `127.0.0.1`, so nothing is exposed to your network.

## Prerequisites

- Lesson C01-L11 sections 4.2-4.7 and the technical demonstration.
- A terminal in the VM (Activities → type "Terminal").
- Stop any server you left running from the lesson's demonstration (Ctrl+C in its terminal): this lab needs ports 8000 and 8080.

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| Ubuntu | 24.04 LTS Desktop | The course VM |
| curl | 8.5.0 (Ubuntu 24.04 package) | `setup.sh` installs it if missing |
| Python | 3.12 (preinstalled) | Runs both servers |
| brewbase-mini v1 | shared course copy in `labs/_shared/brewbase-mini/v1/` | Used as a black box here; you open it up in C01-L12 |

## Get the lab files into the VM

The scripts expect the course's `labs` folder to be in your VM, with LAB11 next to the `_shared` folder, because LAB11 starts the shared brewbase-mini copy in `_shared/brewbase-mini`. Download the course's lab files inside the VM (for example with the VM's web browser from the course website) and place the `labs` folder at `~/c01-labs`, so that this works:

```bash
# Ubuntu 24.04
ls ~/c01-labs
```

```text
LAB01_Measure_The_Size_Of_Real_Data  LAB11_Talk_To_An_API_With_Curl  LAB12_Brewbase_Mini_Run_It_Extend_It_Break_It  ...  _shared
```

(If you set up a shared folder or drag-and-drop in C01-L05, copying from the host works too.)

## What you will build (sketch)

```text
Ubuntu VM
┌──────────────────────────────────────────────────────────────────┐
│  you: curl ──► 127.0.0.1:8000  python3 -m http.server            │
│                                serves ~/c01-lab11/site/shop.json │
│        curl ──► 127.0.0.1:8080  brewbase-mini (menu, orders)     │
│                                                                  │
│  ~/c01-lab11/requests.txt  ◄── your request log (checked)        │
└──────────────────────────────────────────────────────────────────┘
```

## Steps

### Step 1: run the setup script

```bash
# Ubuntu 24.04
cd ~/c01-labs/LAB11_Talk_To_An_API_With_Curl
bash setup.sh
```

```text
started static-json on 127.0.0.1:8000 (pid 4211, log /home/you/c01-lab11/static-json.log)
started brewbase-mini on 127.0.0.1:8080 (pid 4214, log /home/you/c01-lab11/brewbase-mini.log)
ready: record your requests in /home/you/c01-lab11/requests.txt
```

Your process ids and home folder name will differ. If curl was missing, you first see apt installing it (type your password when `sudo` asks).

**Why:** the script copied `shop.json` into `~/c01-lab11/site`, created `~/c01-lab11/requests.txt` from a template, and started two servers in the background, exactly as you could by hand:

```text
python3 -m http.server 8000 --bind 127.0.0.1 --directory ~/c01-lab11/site
BREWBASE_HOST=127.0.0.1 BREWBASE_PORT=8080 python3 ~/c01-labs/_shared/brewbase-mini/v1/brewbase_mini.py
```

Each server writes its log (one line per request) to the `.log` file named in the output. Running in the background means they keep working after the script ends, without occupying a terminal.

### Step 2: open the request log

Open `~/c01-lab11/requests.txt` in the Text Editor (Files → Home → c01-lab11, double-click), or with `gedit ~/c01-lab11/requests.txt &`. Read the comments at the top. You will add one line per request in this form:

```text
METHOD | URL | DATA you sent (or -) | STATUS | FIELD you read | VALUE of that field
```

Keep the file open; add each line as you go and save after each one.

### Step 3: request 1, a static JSON file (expect 200)

```bash
# Ubuntu 24.04
curl -i http://127.0.0.1:8000/shop.json
```

```text
HTTP/1.0 200 OK
Server: SimpleHTTP/0.6 Python/3.12.3
Date: Thu, 12 Nov 2026 10:02:11 GMT
Content-type: application/json
Content-Length: 388
Last-Modified: Thu, 12 Nov 2026 10:01:58 GMT

{
  "shop": "Brewbase Riverside",
  "open_now": true,
  ...
```

(The body is the whole `shop.json` file, shown in the lesson's section 4.5.)

**Do:** read the **city** from the nested `address` object by eye. Write the path in dotted form and the value, then add the line:

```text
GET | http://127.0.0.1:8000/shop.json | - | 200 | address.city | <the city you read>
```

**Why:** 200 means the file existed and was sent. `Content-Length: 388` is the file's size in bytes.

### Step 4: request 2, a file that does not exist (expect 404)

```bash
# Ubuntu 24.04
curl -i http://127.0.0.1:8000/shops.json
```

```text
HTTP/1.0 404 File not found
Server: SimpleHTTP/0.6 Python/3.12.3
Date: Thu, 12 Nov 2026 10:03:40 GMT
Connection: close
Content-Type: text/html;charset=utf-8
Content-Length: 335

<!DOCTYPE HTML>
<html lang="en">
...
```

**Do:** the body is an HTML error page, not JSON, so read a **header** instead: record `Content-Type` and its value. Add the line with method, URL, `-`, the status and the header.

**Why:** 404 proves the server is running (it answered) but nothing exists at that path. The reason phrase "File not found" is chosen by this particular server; the code 404 is what programs rely on.

### Step 5: request 3, the brewbase-mini menu (expect 200)

```bash
# Ubuntu 24.04
curl -i http://127.0.0.1:8080/menu
```

```text
HTTP/1.0 200 OK
Server: BaseHTTP/0.6 Python/3.12.3
Date: Thu, 12 Nov 2026 10:04:05 GMT
Content-Type: application/json
Content-Length: 157

[{"id": 1, "name": "Espresso", "price_cents": 220}, {"id": 2, "name": "Flat white", "price_cents": 310}, {"id": 3, "name": "Chai latte", "price_cents": 340}]
```

**Do:** the top level is an **array** of objects. Read the **name of the second item**; its path is `[1].name` (counting from 0). Record it. Optional: pipe the body through `python3 -m json.tool` to see the structure more clearly: `curl -s http://127.0.0.1:8080/menu | python3 -m json.tool`.

### Step 6: request 4, create an order (expect 201)

```bash
# Ubuntu 24.04
curl -i -X POST -H 'Content-Type: application/json' -d '{"item_id": 2}' http://127.0.0.1:8080/orders
```

```text
HTTP/1.0 201 Created
Server: BaseHTTP/0.6 Python/3.12.3
Date: Thu, 12 Nov 2026 10:05:12 GMT
Content-Type: application/json
Content-Length: 52

{"id": 1, "item": "Flat white", "status": "PENDING"}
```

**Do:** record the line with `POST`, the URL, the data exactly as you sent it (`{"item_id": 2}`), `201`, and the field `status` with its value.

**Why:** POST created a new order, so the server answers 201 Created rather than 200. Run it again: the `id` goes up by one, because POST is not idempotent. (Your id may already be higher if you practised first.)

### Step 7: request 5, the wrong method (expect 405)

```bash
# Ubuntu 24.04
curl -i -X POST http://127.0.0.1:8080/menu
```

```text
HTTP/1.0 405 Method Not Allowed
Server: BaseHTTP/0.6 Python/3.12.3
Date: Thu, 12 Nov 2026 10:06:30 GMT
Content-Type: application/json
Content-Length: 39
Allow: GET

{"error": "this path only accepts GET"}
```

**Do:** record it. For the field, use the `Allow` header (it tells you which method the path accepts) or the `error` key from the JSON body.

**Why:** the path exists, but the application only allows reading it.

### Step 8: explain one more refusal (not recorded)

```bash
# Ubuntu 24.04
curl -s -o /dev/null -w '%{http_code}\n' -X POST http://127.0.0.1:8000/shop.json
```

```text
501
```

**Do:** write one sentence in your notes explaining why the static server answers 501 rather than 405. (Hint: compare with lesson section 7, step 4.)

### Step 9 (optional, needs internet): a public API

GitHub's REST API answers some requests without a key. Read the nested `owner.login` field of a public repository:

```bash
# Ubuntu 24.04
curl -s https://api.github.com/repos/python/cpython | python3 -m json.tool | grep -A 2 '"owner"'
```

```text
    "owner": {
        "login": "python",
        "id": 1525981,
```

You may add this as a sixth line in your log. The check script lists it as `INFO ... not replayed`, because the lab must not depend on an outside service. Do not repeat it in a loop: unauthenticated clients have a small hourly limit.

### Step 10: check your work

```bash
# Ubuntu 24.04
bash check.sh
```

## Validation

`check.sh` reads `~/c01-lab11/requests.txt` and, for every line with a local URL, sends the same request again and compares. It checks that:

- there are at least five request lines, with a 200, a 404 and a 405 among them, at least one POST, and requests to both port 8000 and port 8080;
- each local request really returns the status you recorded;
- each value you read appears in the real response (headers or body).

Expected result when everything is right (your line numbers depend on where you wrote your rows):

```text
PASS 5 request row(s) recorded (at least 5 needed)
PASS a 200 response is recorded
PASS a 404 response is recorded
PASS a 405 response is recorded
PASS at least one POST request is recorded
PASS at least one request to the static JSON server on port 8000
PASS at least one request to brewbase-mini on port 8080
PASS line 10: GET http://127.0.0.1:8000/shop.json returns 200 (you recorded 200)
PASS line 10: the value 'Northbridge' you read for 'address.city' appears in the response
...
All checks passed.
```

Your lab is complete when `check.sh` prints `All checks passed.` and you have written the one-sentence 501 explanation from step 8.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `ERROR: something else already listens on port 8080` from setup.sh | A server from the lesson demo (or C01-L12) is still running | Press Ctrl+C in that terminal, or find it with `ss -ltnp` and stop it; then rerun `bash setup.sh` |
| `ERROR: .../brewbase_mini.py not found` | Only the LAB11 folder was copied | Copy the whole `labs` folder so `_shared` sits next to LAB11 |
| `FAIL line N: expected 6 fields separated by \|` | A missing or extra `\|` in that line | Each line needs exactly five `\|` separators; use `-` for "no data" |
| `FAIL line N: ... could not be sent ... Connection refused` | The servers stopped (for example after a VM reboot) | Run `bash setup.sh` again; it restarts what is missing |
| `FAIL line N: ... returns 400 (you recorded 201)` | The DATA field is not the JSON you sent (for example single quotes inside it) | Write the body exactly as curl sent it, with double quotes: `{"item_id": 2}` |
| `FAIL ... the value ... appears in the response` | A typo, or you recorded a value from a different request | Re-run the request and copy the value exactly, including capital letters |
| `sudo: a password is required` or apt errors in setup | curl was missing and apt needs your password or internet | Run `sudo apt install -y curl` yourself first, then `bash setup.sh` |

## Cleanup

Keep a copy of your log if you want it for your notes, then stop both servers and remove the lab folder:

```bash
# Ubuntu 24.04
cp ~/c01-lab11/requests.txt ~/lab11-requests-copy.txt   # optional
bash cleanup.sh
bash check.sh --cleaned
```

```text
stopped static-json (pid 4211)
stopped brewbase-mini (pid 4214)
removed /home/you/c01-lab11
PASS /home/you/c01-lab11 has been removed
PASS nothing listens on 127.0.0.1:8000
PASS nothing listens on 127.0.0.1:8080
```

curl stays installed; you will use it in the next lessons.

## Stretch goals

- Use `curl -s -o /dev/null -w '%{http_code} %{content_type} %{size_download}\n' URL` on each of your five requests and explain each value printed.
- Watch the server logs while you send requests: `tail -f ~/c01-lab11/brewbase-mini.log` in another terminal (Ctrl+C to stop watching). Match each log line to a request.
- Add a second JSON file of your own design to `~/c01-lab11/site` (for example two shops in an array), request it, and write the paths of three nested values.
