# brewbase-mini

> Course C01 · shared lab application · Status: draft · Python 3 standard library only · Written for this course

brewbase-mini is a deliberately tiny version of the Brewbase coffee-shop ordering system (`01_Master_Curriculum/Reference_Application.md`). It shows a menu and accepts orders over HTTP with JSON, which is enough to teach clients and servers, ports, APIs, services, databases and layered troubleshooting without any framework or installation. The full multi-service Brewbase system appears from C05 on.

| Version | Files | Used in | Stores orders in |
|---|---|---|---|
| v1 | `v1/brewbase_mini.py` (server, about 60 lines), `v1/brewbase_client.py` (client) | C01-L11 (as a black box), C01-L12 (read, run, extend, break) | Memory: lost when the server stops |
| v2 | `v2/brewbase_mini_v2.py` plus an installer that runs it as a systemd service | C01-L18 (layered troubleshooting), C01-SV2 | A SQLite database file on its own small data disk |

Both need only Python 3 (3.12 is preinstalled on Ubuntu 24.04). Nothing is downloaded from the internet.

## The HTTP interface (the "contract")

| Method and path | v1 | v2 | Success reply |
|---|---|---|---|
| `GET /healthz` | yes | yes | `200 {"status": "ok"}` (v2 adds `"version": 2`, and answers `503` with a list of `problems` when it cannot read its database or write to its data disk) |
| `GET /menu` | yes | yes | `200` JSON array of `{"id", "name", "price_cents"}` |
| `GET /orders` | yes | yes | `200` JSON array of `{"id", "item", "status"}` |
| `POST /orders` with body `{"item_id": <id>}` | yes | yes | `201 {"id", "item", "status": "PENDING"}` |
| `GET /` | no | yes | `200` a small HTML menu page |

Errors: unknown path `404`; `POST` to a read-only path `405`; bad order body or unknown item `400`; database problem `500` (v2). Methods with no handler at all (PUT, DELETE) get `501` from Python's `http.server` itself. Every error body is JSON with an `error` key, except the `501`, which is Python's own HTML page.

## Settings (environment variables)

| Variable | Default | Meaning |
|---|---|---|
| `BREWBASE_HOST` | `0.0.0.0` | Address to listen on. `127.0.0.1` = only this machine |
| `BREWBASE_PORT` | `8080` | TCP port to listen on |
| `BREWBASE_DB` | `/var/lib/brewbase-mini/brewbase.db` | v2 only: the SQLite database file |
| `BREWBASE_URL` | `http://127.0.0.1:8080` | Client only: where the server is |

## v1: run it by hand (C01-L11, C01-L12)

```bash
# Ubuntu 24.04 (or any OS with Python 3). Terminal 1:
python3 v1/brewbase_mini.py                 # stop with Ctrl+C
# Terminal 2:
python3 v1/brewbase_client.py menu          # also: order <id>, orders, health
curl -i http://127.0.0.1:8080/menu
```

To run it unattended (as the lab scripts do), start it in the background, wait until `/healthz` answers, and stop it by PID afterwards:

```bash
nohup python3 -u v1/brewbase_mini.py >server.log 2>&1 &
echo $! >server.pid
for i in $(seq 50); do curl -fs http://127.0.0.1:8080/healthz >/dev/null && break; sleep 0.1; done
# ... requests ...
kill "$(cat server.pid)"
```

## v2: install it as a service (C01-L18)

```bash
# Ubuntu 24.04 with systemd, inside the course VM; needs sudo
sudo bash v2/install.sh        # installs, enables and starts the brewbase-mini service; prints its health
systemctl status brewbase-mini
python3 /opt/brewbase-mini/brewbase_client.py menu
sudo bash v2/uninstall.sh      # removes everything install.sh created
```

What `install.sh` creates is listed at the top of the script: the `brewbase` service account, `/opt/brewbase-mini/`, `/etc/brewbase-mini/brewbase.env`, a 16 MB data disk image mounted on `/var/lib/brewbase-mini` (so the "disk full" fault can never fill the VM's main disk), the SQLite database, and the `brewbase-mini.service` unit. Running `install.sh` again gives a fresh, healthy installation.

At start-up v2 checks that it can read its database and write to its data folder. If not, it prints a `FATAL` line (visible with `journalctl -u brewbase-mini`) and exits; systemd retries every 3 seconds. Failing fast like this makes the cause visible instead of serving errors.

## Break switches (troubleshooting labs)

| Script | Lab | Faults |
|---|---|---|
| `../LAB12_*/setup.sh` | C01-LAB12 | v1: a forgotten test web server on port 8080, `BREWBASE_HOST=127.0.0.1`, `BREWBASE_PORT=8081` (plus a host-side port-forwarding change described in the lab) |
| `v2/break.sh` | C01-LAB18, C01-SV2 | v2: two of `network`, `disk`, `stopped`, `port`, `db` at random, or the ones named with `--faults` |

`sudo bash v2/break.sh --reveal` shows the faults of the last run (after you have written your incident note). The `network` fault uses `nmcli` and is never chosen when the environment variable `CI=true`, so automated runs cannot cut off their own machine.

## Verification status

- v1 server and client, and the v2 server, were run on Windows 11 with Python 3.13 on 2026-11-12: every endpoint, the 400/404/405/501/503/500 replies and the client's error handling were exercised and their outputs are the ones shown in the lessons (apart from dates and version strings).
- `install.sh`, `uninstall.sh` and `break.sh` need Ubuntu with systemd and were only syntax-checked (`bash -n`); they have **not yet been run on Linux**. They are exercised by C01-LAB18's scripts in the lab-validation workflow.
