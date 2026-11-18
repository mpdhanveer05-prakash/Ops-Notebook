# L14 Knowledge Check — Answers

1. **c** — The main advantage of a monorepo is atomic cross-service changes in one PR. The other options are either advantages of polyrepos or neutral.
2. **c** — `git submodule update --init --recursive` both initialises the submodule configuration and fetches the recorded commit. `--recursive` handles nested submodules.
3. **c** — `--filter=blob:none` is a partial clone filter: the commit graph and trees are downloaded but file contents (blobs) are fetched on demand when first accessed.
4. **c** — Git LFS stores the actual binary data on a separate server. The repository contains a small pointer file (~130 bytes) that the LFS client uses to fetch the real file.
5. **b** — The key advantage of the pre-commit framework is that `.pre-commit-config.yaml` is committed to the repository and versioned. Everyone who clones gets the same hooks after running `pre-commit install`.
6. `git lfs install` (once per machine), `git lfs track "*.psd"` (adds the rule to `.gitattributes`), `git add .gitattributes && git commit -m "chore: track PSD files with LFS"`.
7. Use `git filter-repo --strip-blobs-bigger-than 10M` (or specifically target the file). Force-push the rewritten history. All existing clones must fetch the new history (easiest to re-clone). Set up LFS before future large file commits. This is disruptive to the entire team and cannot be avoided once the file is in history.
8. `git sparse-checkout init --cone && git sparse-checkout set services/orders-api`
