# C05-L18 Packaging and distributing internal tools: knowledge check answers

1. **b) `brewctl-1.2.0-py3-none-any.whl`.** The five fields are name, version, Python tag (`py3`), ABI tag (`none`) and platform tag (`any`): one file for every platform. (a) is an sdist; (c) is a wheel built for CPython 3.13 on 64-bit Windows, which a pure-Python project does not need; (d) is not a valid wheel name, because the fields are separated by dashes.

2. **A wheel is the built artifact; an sdist is the source archive.** Installing a wheel copies files into `site-packages` and runs no build code, so it is fast and predictable. An sdist must be built first, which needs the build backend and runs build logic. You publish both: the wheel is what most people install, and the sdist lets others rebuild for another platform and lets auditors see what the wheel was built from. (The build in the lesson even builds the wheel *from* the sdist, so a defective sdist is caught immediately.)

3. **setuptools was used by default (there is no `[build-system]`) and refuses to guess which of two top-level directories is the package.** `data/` (sample data) sits beside `brewctl/`. Fix 1: use the **src layout**, moving the package to `src/brewctl/`, so that only `src/` is searched. Fix 2: configure discovery explicitly (for hatchling `[tool.hatch.build.targets.wheel] packages = ["src/brewctl"]`; for setuptools `packages` or `py_modules`). Also add a `[build-system]` table so the backend is a deliberate, pinned choice.

4. **Entry point.**

   ```toml
   [project.scripts]
   brewctl = "brewctl.cli:main"
   ```

   The installer generates a launcher that imports `brewctl.cli`, calls `main()` and passes its return value to `sys.exit()`. A function that returns an integer therefore sets the process exit code: `0` becomes success, `3` is what the shell sees in `$?`. If `main()` returned `None`, the exit code would be 0, which is why `main` should always return the code explicitly.

5. **Two likely causes.** (a) The code opens `defaults.toml` by a relative path (`open("defaults.toml")`), which only works when the current directory happens to be the package directory. (b) The build did not include the file in the wheel, because of the backend's inclusion rules. How to tell: list the wheel (`python -m zipfile -l dist/*.whl`); if the file is absent it is (b), if present then look at how the code opens it. The fix for the code is `importlib.resources.files("brewctl").joinpath("defaults.toml")`; for the build, package the file (with hatchling, files inside the package directory are included) and add a wheel-contents check to the release.

6. **The MAJOR version: 2.0.0.** A new subcommand alone would be a MINOR change (1.5.0), but renaming a JSON key breaks every script that reads `error_rate_pct`. For a CLI, output formats, keys, options and exit codes are the public API, so a breaking change means MAJOR. The alternative that keeps the version 1.5.0 is to *add* `error_rate` and keep `error_rate_pct` for a deprecation period, removing the old key in 2.0.0.

7. **Installed version with a fallback.**

   ```python
   from importlib.metadata import PackageNotFoundError, version

   try:
       __version__ = version("brewctl")
   except PackageNotFoundError:
       __version__ = "0.0.0+unknown"
   ```

   `version()` reads the metadata of the installed distribution (the number from `pyproject.toml`), so there is one source of truth. The fallback covers running from a source tree where the package was never installed.

8. **The version already exists on the index.** Indexes treat a published version as immutable. Most likely `pyproject.toml` still said an older version (for example `1.2.9`, already uploaded) so the artifacts were named `brewctl-1.2.9...`, or the same release was uploaded twice. Recovery: do not delete and re-upload the same number. Correct the version (or bump to a new patch such as `1.3.1`), make a new tag, rebuild and upload. Prevent it with a CI check that the tag equals the version in `pyproject.toml`, as in the lab's `check.sh`.

9. **(a) 40 laptops: a private index** with `pipx install brewctl`, because people want a one-line install, upgrades and rollback by version, and each tool in its own environment. **(b) Nightly Kubernetes job: a container image,** built from the released wheel, because the node should not need Python or dependencies and the image tag is the version. **(c) A helper on three legacy servers: a zipapp** if the servers have a compatible Python and the helper's dependencies are pure Python (or `--find-links` with the wheel for an air-gapped host); it avoids operating an index for three machines, at the price of manual updates.

10. **Dependency confusion.** With `--extra-index-url`, pip considers both indexes equal and installs the highest version number found anywhere. An attacker can publish a package with your internal name and a higher version (say `99.0`) on the public index, and your machines will install it. Use a single index that proxies PyPI (so you control what arrives), reserve your internal names, and avoid mixing indexes on the command line.
