# C02-L05 Practical assignment: reference solution

Open only after you have a complete answer of your own. Commands are for ubu1 on a test copy of the repaired C02-LAB05 tree; outputs are illustrative.

```bash
# 0. A test copy you own
sudo cp -a /srv/brewbase-web ~/bb-test && sudo chown -R learner: ~/bb-test && cd ~/bb-test
wc -l deploy.log                                   # 8 deploy.log

# 1. Deploy 20261119 atomically
cp -a releases/20261112-2 releases/20261119
echo 20261119 > releases/20261119/VERSION
readlink current                                   # releases/20261112-2
ln -s releases/20261119 current.new && mv -T current.new current
readlink current                                   # releases/20261119
echo "$(date -u +%FT%TZ) deployed 20261119, current -> releases/20261119" >> deploy.log

# 2. Roll back atomically
ln -s releases/20261112-2 current.new && mv -T current.new current
readlink current                                   # releases/20261112-2
echo "$(date -u +%FT%TZ) rolled back, current -> releases/20261112-2" >> deploy.log

# 3. Recent changes and dangling links
find . -mmin -30 -ls
find . -xtype l                                    # no output: no dangling links

# 4. The log grew by one line per action (three in total after step 5)
tail -n 3 deploy.log

# 5. Archive all but the live (20261112-2) and previous (20261119) releases
ls releases                                        # 20261112-2  20261119  (after LAB05 only these remain)
#    In this tree nothing else is left to archive; with older releases present, e.g. 20261105:
#    tar --zstd -cf archive/releases-$(date +%Y%m%d).tar.zst releases/20261105
#    tar -tf archive/releases-$(date +%Y%m%d).tar.zst | grep config/app.conf
#    rm -r -- releases/20261105
echo "$(date -u +%FT%TZ) archive step: nothing older than the previous release" >> deploy.log
wc -l deploy.log                                   # 11 deploy.log

# 6. Which releases serve the winter menu?
grep -rl 'menu_file=public/menu-winter.html' releases
```

```text
releases/20261112-2/config/app.conf
releases/20261119/config/app.conf
```

## Marking notes

- Both switches must use a new link plus `mv -T` (or `ln -sfn` with a written note that it is not atomic, for partial credit).
- `deploy.log` must only ever be appended with `>>`; any `>` on it fails the criterion.
- Step 5 must show `tar -tf` output before any `rm`, and `rm` must name exact directories. Accept learners who create an extra old release (for example a copy named `20261101`) to practise the step.
- Accept `.tar.gz` instead of `.tar.zst` if `zstd` is missing.
- Common error: `cp -r` instead of `cp -a` (timestamps change, so `find -mmin -30` lists the whole new release; that is expected anyway, but metadata is lost).
