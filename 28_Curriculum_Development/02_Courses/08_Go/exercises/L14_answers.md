# L14 Knowledge Check — Answers

| Q | Answer | Explanation |
|---|---|---|
| 1 | **B** | `CGO_ENABLED=0` disables cgo, so the linker cannot include any C libraries, producing a fully static binary. |
| 2 | **B** | `ldd` showing `libc.so.6` means cgo was used. Set `CGO_ENABLED=0` and rebuild. |
| 3 | **B** | `-X main.version=v1.2.3` sets the package-level variable `version` in `package main` to the string `v1.2.3` at link time. |
| 4 | **B** | `gcr.io/distroless/static:nonroot` includes CA certificates needed for HTTPS and runs as non-root. `FROM scratch` has no certificates. |
| 5 | **B** | `--snapshot` specifically avoids pushing to GitHub and does not require a Git tag — it only builds locally. |
| 6 | **B** | `-trimpath` replaces absolute build-machine paths in the binary with module-relative paths, making builds reproducible. |
| 7 | **B** | `checksums.txt` contains SHA-256 hashes for each archive; verify with `sha256sum --check checksums.txt`. |
| 8 | **B** | `USER nonroot:nonroot` in the Dockerfile sets the user for the container process. The `:nonroot` tag also sets a non-root user as default, but explicit `USER` is clearer and always wins. |
