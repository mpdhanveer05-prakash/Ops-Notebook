# C02-L06 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: listing human accounts</summary>

`getent passwd` prints every account; `awk -F: '$3 >= 1000 && $3 < 60000'` keeps human UIDs (65534, `nobody`, is above 60000). Print fields 1 and 5 for name and full name, then run `id` on each.
</details>

<details><summary>Hint 2: password status</summary>

`sudo chage -l user` gives the ageing; `sudo passwd -S user` gives a one-word status (`PS` set, `LK` locked on Rocky). Field 3 of `/etc/shadow` = 0 means "must change".
</details>

<details><summary>Hint 3: UID 0 and wheel</summary>

`awk -F: '$3 == 0' /etc/passwd`; `getent group wheel`; `sudo passwd -S root`.
</details>

<details><summary>Hint 4: Meera's rule</summary>

One drop-in file, two commands with full paths and exact arguments (`/usr/bin/journalctl -u brewbase-web.service`, and the same for orders). `journalctl` shows output in a pager that can start a shell: add `--no-pager` to both allowed commands so that is not possible. Validate with `visudo -cf`, install with mode 0440.
</details>

<details><summary>Hint 5: files with no owner</summary>

`sudo find / -xdev -nouser -ls 2>/dev/null`. After LAB06, files from removed accounts would appear here if `userdel` ran without `-r`.
</details>
