# C16-L11 Troubleshooting: orders-api cannot reach the database: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: structure of the script</summary>

One block per layer, each printing exactly one line that starts with `PASS` or `FAIL`. After a `FAIL`, print a short "next:" suggestion and `exit 1` so later layers do not run. Finish with `exit 0`. Keep the script read-only: it observes, it never changes a rule or a route.
</details>

<details>
<summary>Hint 2: telling a timeout from a refusal in Bash</summary>

Record the time before and after `nc -vz -w 3 ADDRESS PORT` (for example with `date +%s`). A failure that took about the full `-w` period is a timeout; a failure that returned at once is a refusal or an unreachable error. Print the captured `nc` message too, because its wording shows which.
</details>

<details>
<summary>Hint 3: the route layer</summary>

`ip route get ADDRESS` exits non-zero and prints `Network is unreachable` when no route matches. Test the exit status, not only the text. Print the first line of a healthy answer, which names the next hop and the source address.
</details>

<details>
<summary>Hint 4: choosing the fourth fault</summary>

Pick a fault that your script reports at a *different* layer or in a *different way* than the three in the lab. A wrong subnet mask (`/25` instead of `/24`) makes some addresses unreachable while others work, so test an address on each side of the boundary. A REJECT rule gives an instant refusal-like failure with a different message (`icmp-port-unreachable` or `admin prohibited`), so compare it with a real listener refusal.
</details>

<details>
<summary>Hint 5: the incident note</summary>

Cause describes the system ("the route table lacked..."), never a person. Prevention names mechanisms (a reachability test in the pipeline, a review rule, a flow log), not intentions ("be careful").
</details>
