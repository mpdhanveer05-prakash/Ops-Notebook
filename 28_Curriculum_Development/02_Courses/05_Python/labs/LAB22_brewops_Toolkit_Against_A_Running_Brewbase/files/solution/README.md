# brewops

Operations toolkit for Brewbase: service health checks, access-log error rate, stuck-order detection and webhook alerts with deduplication.

## Install

```bash
python3 -m venv /opt/brewops/venv
/opt/brewops/venv/bin/pip install brewops-0.1.0-py3-none-any.whl   # or: pipx install brewops-0.1.0-py3-none-any.whl
brewops --version
```

Requires Python 3.12 or newer. Development: `pip install -e . && make check` (ruff, mypy, pytest).

## Configuration

Settings come from `brewops.toml` (in the current directory, or `--config FILE`), then environment variables override them.

| Setting | File key | Environment variable | Default |
|---|---|---|---|
| Orders API base URL | `api_url` | `BREWOPS_API_URL` | `http://127.0.0.1:18080` |
| API token (secret) | never in the file | `BREWOPS_TOKEN` | none |
| Alert webhook (secret URL) | never in the file | `BREWOPS_WEBHOOK_URL` | empty: alerts disabled |
| Alert state file | `state_file` | `BREWOPS_STATE` | `brewops-state.json` |
| Stuck after (minutes) | `stuck_minutes` | - | 30 |
| Log error limit (percent) | `max_error_rate` | - | 1.0 |
| Repeat an open alert after (minutes) | `repeat_minutes` | - | 60 |
| HTTP timeout (seconds) | `timeout_seconds` | - | 2.0 |

Services to probe are `[[services]]` tables with `name` and `url`.

## Usage

```text
brewops health            probe every configured service
brewops logs FILE         5xx rate of an NGINX access log
brewops stuck             PENDING orders older than stuck_minutes
brewops run [--log FILE]  everything above, then alert on new failures
```

Add `--output json` for machine-readable output.

## Exit codes

| Code | Meaning | First thing to do |
|---|---|---|
| 0 | every check passed | nothing |
| 1 | at least one check failed | read the `FAIL` lines; each names the check |
| 2 | bad usage or configuration (no token, unreadable file, invalid TOML) | read the one-line message on stderr |

## Failure modes

| You see | Cause | Action |
|---|---|---|
| `FAIL orders-api-ready: HTTP 503` | the API is up but cannot serve (database pool, dependency) | check the orders-api log; this is the signal for load balancers too |
| `FAIL kitchen-worker: unreachable: ConnectionError` | worker process down or wrong port | `systemctl status` or the container state; restart |
| `FAIL stuck-orders: 2 PENDING over 30 min: [2003, 2005]` | the worker is not consuming the queue | look at the worker first, then the queue; do not cancel orders blindly |
| `FAIL stuck-orders: orders API unreachable` | API down or `BREWOPS_API_URL` wrong | `curl -i $BREWOPS_API_URL/healthz` |
| `brewops: BREWOPS_TOKEN is not set` | scheduler environment lacks the token | put it in the unit's `EnvironmentFile=` (mode 0600) |
| no alert although a check fails | the same alert was already sent less than `repeat_minutes` ago, or the webhook URL is unset | see `brewops-state.json`; delete the key to force a resend |

## Runbook: the job failed at 02:00

1. `journalctl -u brewops.service -n 50` shows the last run and its exit code.
2. Run by hand exactly as the service does: `systemd-run --wait --pipe -p User=brewops -p EnvironmentFile=/etc/brewops/brewops.env /opt/brewops/venv/bin/brewops run`.
3. Exit 1 means Brewbase has a problem, not brewops; exit 2 means brewops is misconfigured.
4. The state file is safe to delete: the worst outcome is one repeated alert.
