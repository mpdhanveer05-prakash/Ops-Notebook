#!/usr/bin/env python3
"""acceptance.py - acceptance tests for the C05-LAB14 receiver. Starts its own chat sink (8143) and receiver (8144).

Usage: python acceptance.py RECEIVER_PY      (run with the lab's virtual-environment Python; needs Flask and requests)
Prints PASS/FAIL lines; exits 1 if any test fails.
"""
import json
import os
import subprocess
import sys
import time
import urllib.request
import uuid

here = os.path.dirname(os.path.abspath(__file__))
receiver = os.path.abspath(sys.argv[1])
SINK, RECV = 8143, 8144
SECRET = "lab-webhook-secret"
fails = 0


def report(ok, text):
    global fails
    print(("PASS " if ok else "FAIL ") + text)
    fails += not ok


def send(event, payload, *flags):
    out = subprocess.run([sys.executable, os.path.join(here, "send_event.py"), f"http://127.0.0.1:{RECV}/webhook",
                          event, os.path.join(here, payload), *flags], capture_output=True, text=True, timeout=20)
    code = out.stdout.split(" ", 1)[0]
    return int(code) if code.isdigit() else 0


def messages():
    with urllib.request.urlopen(f"http://127.0.0.1:{SINK}/messages", timeout=5) as r:
        return [m["text"] for m in json.load(r)["messages"]]


def wait_for(count, seconds=5):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if len(messages()) >= count:
            break
        time.sleep(0.1)
    time.sleep(0.5)                       # a moment for any wrongly sent extra message to arrive
    return messages()


def wait_up(port):
    for _ in range(100):
        try:
            urllib.request.urlopen(f"http://127.0.0.1:{port}/healthz", timeout=1)
            return True
        except OSError:
            time.sleep(0.1)
    return False


sink = subprocess.Popen([sys.executable, os.path.join(here, "chat_sink.py"), "--port", str(SINK)],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
env = dict(os.environ, WEBHOOK_SECRET=SECRET, SINK_URL=f"http://127.0.0.1:{SINK}/hook", PORT=str(RECV))
srv = subprocess.Popen([sys.executable, receiver], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
try:
    if not (wait_up(SINK) and wait_up(RECV)):
        print("FAIL the sink or your receiver did not start (run it by hand to see the error)")
        sys.exit(1)

    report(send("push", "push.json", "--no-signature") == 401, "a delivery without a signature gets 401")
    report(send("push", "push.json", "--bad-secret") == 401, "a delivery signed with the wrong secret gets 401")
    report(send("push", "push.json", "--tamper") == 401, "a delivery whose body was changed after signing gets 401")
    report(wait_for(0) == [], "rejected deliveries produce no chat message")

    d1 = str(uuid.uuid4())
    report(send("push", "push.json", "--delivery", d1) == 202, "a correctly signed push gets 202")
    msgs = wait_for(1)
    report(len(msgs) == 1, f"exactly one chat message for the push (got {len(msgs)})")
    report(bool(msgs) and "main" in msgs[0] and "ana" in msgs[0] and "2 commit" in msgs[0] and "9fceb02" in msgs[0],
           f"the push message names branch, pusher, commit count and head: {msgs[0] if msgs else None!r}")

    report(send("push", "push.json", "--delivery", d1) == 409, "the same delivery id again gets 409")
    report(len(wait_for(1)) == 1, "the redelivery produced no second chat message")

    report(send("workflow_run", "workflow_run.json") == 202, "a signed workflow_run gets 202")
    msgs = wait_for(2)
    report(len(msgs) == 2, f"exactly one more chat message (total {len(msgs)})")
    report(len(msgs) == 2 and "Deploy brewbase" in msgs[1] and "failure" in msgs[1],
           f"the workflow message names the workflow and its conclusion: {msgs[1] if len(msgs) > 1 else None!r}")

    report(send("ping", "push.json") == 200, "a signed ping gets 200")
    report(send("issues", "push.json") == 202, "an event type we do not handle is acknowledged with 202")
    report(len(wait_for(2)) == 2, "ping and ignored events post nothing")

    t0 = time.monotonic()
    send("push", "push.json")
    report(time.monotonic() - t0 < 2, "the receiver answers within 2 seconds")
finally:
    for p in (srv, sink):
        p.terminate()
        p.wait()
print("---")
print("All acceptance tests passed." if fails == 0 else f"{fails} acceptance test(s) failed.")
sys.exit(1 if fails else 0)
