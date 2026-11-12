# C02-L02 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: start from the file you already have</summary>

Copy `ubu1-autoinstall.yaml` to `ubu2-autoinstall.yaml` and change only what differs: the address in `network`, the `hostname`, the user's `name` and `gecos`, the package list and the `runcmd` marker. Fewer edits means fewer chances to break the indentation.
</details>

<details><summary>Hint 2: a new seed needs new meta-data</summary>

cloud-init remembers machines by their `instance-id`. Write a `meta-data` file for ubu2 with its own `instance-id` (for example `ubu2-01`) and `local-hostname: ubu2`, and build the seed from the ubu2 files: `cloud-localds ubu2-seed.iso ubu2-autoinstall.yaml ubu2-meta-data`.
</details>

<details><summary>Hint 3: packages that are also services</summary>

On Ubuntu, installing `nginx` also enables and starts it, so you do not need any extra command for the web server to answer. If `curl` from ubu1 gets "Connection refused", check `systemctl is-active nginx` on ubu2.
</details>

<details><summary>Hint 4: RAM on an 8 GB host</summary>

Three 2 GB VMs plus your host do not fit in 8 GB. Shut rocky1 down while you build and test ubu2, or give ubu2 1.5 GB (1536 MB): nginx needs very little.
</details>

<details><summary>Hint 5: proving the second rebuild is identical</summary>

Before destroying ubu2 the first time, save the output of `hostname; id deploy; ip -br address; dpkg -l tree jq nginx | tail -n 3` to your notebook. Run the same commands after the second rebuild and compare. Only `/etc/ubu2-built` (the time) and the SSH host key should differ. Remember `ssh-keygen -R 192.168.56.13` on the host.
</details>
