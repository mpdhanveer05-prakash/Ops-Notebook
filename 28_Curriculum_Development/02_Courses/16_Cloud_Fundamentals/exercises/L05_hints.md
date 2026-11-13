# C16-L05 Cloud virtual machines and cloud-init bootstrapping: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: start from the lab file</summary>

Copy the lab's `user-data.yaml` and change only what the worker needs: the user and key stay, `nginx` goes, `python3` and `python3-venv` come in, the page and server block are replaced by a script and a unit file, and the firewall keeps only `22/tcp`.
</details>

<details>
<summary>Hint 2: the systemd unit</summary>

A unit has three sections: `[Unit]` with `Description=` and `After=network.target`, `[Service]` with `User=brewops`, `ExecStart=/usr/bin/python3 /opt/brewbase/worker.py` and `Restart=on-failure`, and `[Install]` with `WantedBy=multi-user.target`. Write it with `write_files` and then run `systemctl daemon-reload` and `systemctl enable --now brewbase-worker` from `runcmd`.
</details>

<details>
<summary>Hint 3: directory ownership</summary>

`write_files` creates `/opt/brewbase` as root. The script only needs to be readable by `brewops`, so `permissions: "0644"` works for a Python script run with `python3 script`. If you make it executable, quote `"0755"`.
</details>

<details>
<summary>Hint 4: the sizing arithmetic</summary>

CPU per second = orders per second x CPU per order = 5 x 10 ms = 50 ms = 0.05 of one vCPU. Compare with a burstable baseline (for example 20 percent): the average load is well below it, so a burstable size is suitable if the worker is idle between order bursts and the credit balance is monitored.
</details>

<details>
<summary>Hint 5: the three billing states</summary>

Make a table with rows Running, Stopped and Deleted and columns Compute, Disk, Public address. Then add one sentence per cell where the answer is "depends on the provider", saying what you would check on the pricing page.
</details>

<details>
<summary>Hint 6: self-review checklist</summary>

First line `#cloud-config`; no tabs; every `permissions` quoted; no secrets; the unit file starts with `[Unit]`; `daemon-reload` before `enable`; the sizing file shows the multiplication; each billing cell filled.
</details>
