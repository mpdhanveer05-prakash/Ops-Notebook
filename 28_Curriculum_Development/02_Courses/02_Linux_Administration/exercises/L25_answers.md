# C02-L25 Knowledge check: answers

1. **b) 7 minutes.** Kerberos (and therefore Active Directory logins) rejects tickets when clocks differ by more than its tolerance, 5 minutes by default. Two seconds (a) mostly affects log correlation; an hour (c) also breaks Kerberos, but 7 minutes is already enough, so it breaks *first* at the smallest skew listed.

2. **c) Core packages changed since boot; a reboot is required.** `-r` checks whether packages such as the kernel, glibc or systemd were updated after the last boot; exit status 1 means a reboot is needed (0 means not). It does not report available updates (b; that is `dnf check-update`) and per-service restarts are `dnf needs-restarting -s` (d).

3. **UTC has no daylight-saving jumps and is the same everywhere,** so logs from different servers, cloud services and monitoring line up without conversion, timestamps never repeat or skip an hour in spring and autumn, and scheduled jobs do not run twice or not at all on change days. People convert to local time when they read; machines store one unambiguous reference. A single-country team still uses SaaS tools, cloud APIs and colleagues elsewhere that all speak UTC.

4. ```bash
   sudo systemctl enable --now chronyd
   sudo timedatectl set-ntp true
   sudo chronyc -a makestep          # step immediately instead of slewing
   chronyc waitsync 30 0.5           # wait (up to 30 tries) until the offset is small
   timedatectl                       # System clock synchronized: yes, NTP service: active
   chronyc tracking                  # offset in micro- or milliseconds
   ```
   If it does not synchronise, check `chronyc sources -v` (reachable sources are marked `^*`/`^+`, unreachable `^?`) and whether outbound UDP 123 is allowed.

5. (1) Record the finding: `sudo ss -tulpn | grep 8081` gives the PID. (2) Identify: `systemctl status PID` gives the unit (for example `legacy-debug.service`); `systemctl cat legacy-debug` shows what it runs (`python3 -m http.server 8081 --directory /opt/legacy`); `rpm -qf` or `dpkg -S` on any files shows whether a package owns them; `journalctl -u legacy-debug` shows since when and who accessed it. (3) Assess: it serves a directory to the whole network (and in the lab that directory contains a password), no documentation mentions it. (4) Decide with the owner if possible; for an unauthenticated file server exposing secrets, stop it now: `sudo systemctl disable --now legacy-debug`. (5) Verify with `ss -tulpn` from the server and a connection test from another machine; rotate the exposed secret; record the decision in the runbook's Known issues.

6. **Check:** that the GRUB default points at the new kernel (`sudo grubby --default-kernel` should print `/boot/vmlinuz-...503.21.1...`); that the server is healthy now (`systemctl --failed`, application checks) so you can compare after; that you have console access and, for important servers, a snapshot or backup; and that `dnf needs-restarting -r` confirms the reboot. **When:** in the agreed maintenance window, announced to users, not immediately on an important production server and not at the end of the day. Afterwards verify `uname -r`, failed units, services and the application from the user's side, and note it.

7. **Purpose, Access, Services, Checks, Known issues** (plus an optional change log). Known-issue examples for legacy1: "`/opt/legacy/conf/app.ini` contains a plain-text password that was exposed by legacy-debug on port 8081; rotate with the application owner, file restricted to root; review by <date>", or "nightly-report has no schedule since the takeover; scheduled jobs are added in C06; run by hand meanwhile".

8. **Time first** because almost everything else depends on it: package managers and TLS may fail near certificate and metadata boundaries, authentication can fail, and the logs you are about to read to diagnose the other faults are only trustworthy with a correct clock. **Reboot last** because it tests all fixes at once: the services you repaired, the units you disabled and the new kernel must all come back correctly after a clean start, and you only want to interrupt the server once, inside a window.
