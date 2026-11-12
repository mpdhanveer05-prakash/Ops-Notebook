# C02-L05 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: a test copy you own</summary>

Work on a copy so mistakes cost nothing: `sudo cp -a /srv/brewbase-web ~/bb-test && sudo chown -R learner: ~/bb-test`. Then `cd ~/bb-test` and use relative paths throughout, so the runbook works anywhere.
</details>

<details><summary>Hint 2: deploy and roll back</summary>

`cp -a releases/20261112-2 releases/20261119`, then change `VERSION` with `echo 20261119 > releases/20261119/VERSION`. The switch is lesson section 4.4's two-step pattern; the rollback is the same pattern with the older name. Show `readlink current` before and after each.
</details>

<details><summary>Hint 3: recent files and dangling links</summary>

`find . -mmin -30` and `find . -xtype l`. Add `-ls` to see times.
</details>

<details><summary>Hint 4: logging safely</summary>

`echo "$(date -u +%FT%TZ) switched current -> releases/20261119" >> deploy.log`. Check the line count with `wc -l deploy.log` before and after: it must grow by one.
</details>

<details><summary>Hint 5: archive, verify, delete</summary>

`tar --zstd -cf archive/releases-$(date +%Y%m%d).tar.zst releases/<name>`, then `tar -tf` on it and look for each release's `config/app.conf`. Only then `rm -r` the exact directory names.
</details>

<details><summary>Hint 6: one grep</summary>

`grep -l` prints file names only; `-r` searches a tree. Search `releases/` for the exact text.
</details>
