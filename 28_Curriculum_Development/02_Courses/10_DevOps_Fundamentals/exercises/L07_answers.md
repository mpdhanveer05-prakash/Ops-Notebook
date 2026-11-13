# C10-L07 Infrastructure automation and everything as code: knowledge check answers

1. **b) The gradual divergence between a system's real state and its intended state, or between supposedly identical systems.** (a) is load, (c) is latency, (d) is a failed deployment; none describes a divergence of configuration.

2. **Imperative** lists the steps: a shell script that creates a server, installs a package and starts a service. **Declarative** states the end state: a file saying "one server of this size with this package and this service running", and a tool works out the steps. Drift is easier to detect with a declarative description because the tool can compare the declared state with the observed state and show the difference, instead of replaying steps that may already have been done.

3. **b) It adds a duplicate line each run; idempotence.** An idempotent operation gives the same result whether run once or many times. Fix: check first (`grep -qxF 'export MODE=prod' ~/.profile || echo 'export MODE=prod' >> ~/.profile`).

4. **Mutable:** change by modifying the running server; drift arises from each server's separate history of changes; rollback means undoing changes, which may be hard. **Immutable:** change by building a new image and replacing servers; drift is eliminated by design because servers are never modified; rollback is redeploying the previous image. **Precondition (one):** state and configuration live outside the instance (durable storage, run-time config); an automated image build and deploy pipeline exists; replacement is fast and safe.

5. **Why:** under reconciliation (GitOps) a controller continuously compares the actual state with the desired state in Git and corrects differences, so a manual edit is treated as drift and reverted. **Process fix:** a fast, safe route to change through Git (an emergency pull request with one reviewer and a quick pipeline) plus an audited break-glass procedure that pauses reconciliation for a limited scope and time, followed by a pull request that records the change. The cultural change: "I fixed it by hand" becomes "I changed the code".

6. **The four principles:** (1) *Declarative*: the system is described as a desired end state. (2) *Versioned and immutable*: the desired state is stored with history and cannot be silently changed. (3) *Pulled automatically*: agents fetch the desired state, instead of an outside system pushing changes in. (4) *Continuously reconciled*: agents keep comparing actual to desired and correct differences. **Principle 4** makes drift correct itself.

7. **Compiling a different artifact per environment** breaks the build, release, run separation (factor V): what was tested is not what is deployed; fix by building once and promoting the same artifact. **The production password in a repository file** breaks config in the environment (factor III) and is a security problem: configuration, especially credentials, must be supplied at run time; fix by removing it from Git, rotating the password because it has been exposed, and injecting it from a secrets mechanism. (Dev/prod parity, factor X, is also at risk when environments are built differently.)

8. **Scores:** (a) 20 × 1 × 2 = 40; (b) 2 × 5 × 2 = 20; (c) 1 × 3 × 5 = 15. **Order:** a, b, c. **Still rehearse or automate (c) rotate a key:** its risk is the highest (5), so doing it wrong for the first time during an incident would be costly; the low score only reflects how rarely it happens. Automate it, or rehearse it on a schedule.

9. **Example:**
   ```bash
   if grep -qxF 'MODE=prod' app.env 2>/dev/null; then
     echo unchanged
   else
     echo 'MODE=prod' >> app.env
     echo changed
   fi
   ```
   The first run prints `changed` (and the file contains one `MODE=prod` line); the second run prints `unchanged` and changes nothing. `-q` is quiet, `-x` matches the whole line, `-F` treats the text as a fixed string, not a pattern. (The script must be run in a folder where `app.env` can be created; `touch app.env` first if the file does not exist, otherwise `grep` returns an error that the `2>/dev/null` hides and the line is added, which is also correct.)
