# C12-L10 Diagnosing failed and slow builds: knowledge check answers

1. **b.** The context is the last argument of `docker build`, here `services/orders`. `COPY shared/greeting.json` is resolved inside it, finds nothing and fails with a "not found" error. Docker does not search upwards (c), the Dockerfile's location does not define the context (d), and the repository root is not involved (a). Fix: build with the repository root as the context (`docker build -f services/orders/Dockerfile .`) and write the paths relative to it.

2. **b.** The install step is reused when its inputs (the manifests it depends on, and its parent) are unchanged. Copying only `package.json` and the lock file first makes the install depend only on them. (a) does the opposite; (c) disables the cache; (d) changes the network mode, not caching.

3. (1) The context is not what you think: `config/` is outside the context directory, or the build is started from a different directory. (2) `.dockerignore` at the context root excludes `config` (or a pattern that matches it), so the builder never sees it. How to tell: print the context contents with a throwaway Dockerfile (`COPY . /ctx` then `ls -R /ctx`) or run an offline pre-flight, and read the context argument of the `docker build` command and the `.dockerignore` at its root. A third acceptable reason: the file is untracked or generated and missing from the CI checkout (`git ls-files config`).

4. Likely causes: (a) dependency or build folders in the context (`node_modules`, `bin`, `obj`): add them to `.dockerignore`; (b) `.git` or large data/test fixtures: ignore them, or use an allow-list ignore file; (c) the context is set too high in the tree (home directory, monorepo root) when one subfolder is enough: use a narrower context or an allow-list. Confirm with `du -sh` and a throwaway `COPY . /ctx` build, and verify that the size falls after the change.

5. CRLF line endings: the first line is `#!/bin/sh` followed by a carriage return, so the kernel looks for an interpreter that does not exist; the script itself exists, which is why `ls` lists it. Confirm: `file docker-entrypoint.sh` ("with CRLF line terminators") or `head -1 docker-entrypoint.sh | od -c` showing `\r`, or `tr -cd '\r' < file | wc -c` greater than 0. Permanent fix: convert the file to LF, commit it, and add `.gitattributes` with `*.sh text eol=lf` (plus a CI check that fails on carriage returns). Stripping them with `sed` in the Dockerfile is only a safety net.

6. The `RUN` runs as `node` and `/app` is owned by root, so `mkdir /app/uploads` fails with permission denied and the build stops at that step. Fix: do it before `USER node`, with `RUN mkdir -p /app/uploads && chown node:node /app/uploads`, or create the directory as part of a `COPY --chown`.

7. A step that references an `ARG` is invalidated when the value changes, and because every later step has the invalidated step as its parent, all later steps are invalidated too. If `GIT_SHA` changes on each commit and is declared early, everything after it (including the dependency install) re-runs every time. Declare it late, just before the `LABEL` that uses it, so only the last steps are affected.

8. `--network=host` makes the build steps use the host's network namespace instead of an isolated one. If the build then works, the problem lay in the isolated network path (DNS configuration, proxy, firewall). It is a poor permanent fix because it weakens isolation (build steps can reach host-local services), makes the build depend on the host's network, and leaves the real cause (for example the daemon's DNS settings or a missing proxy argument) unrepaired for other machines and CI.

9. `.gitattributes`:

   ```text
   *.sh text eol=lf
   Dockerfile text eol=lf
   ```

   Apply to an existing repository: `git add --renormalize .` then commit (`git commit -m "Normalise line endings"`). Developers with existing checkouts may need to re-checkout the files.
