# C07-L12 Modules and the PowerShell Gallery: knowledge check answers

1. **b) `BrewOps.psd1`.** The manifest is a data file read without running code. The `.psm1` holds (or loads) the code, `.ps1xml` files hold formatting or type data, and a function file is just one source file.

2. **b.** With `*`, PowerShell cannot know the command list without loading the module (slower discovery and auto-loading), and any function added to the module is exported whether you meant it or not. (a) and (d) are false; (c) is not the main concern.

3. The version folder lets several versions of a module be installed side by side. PowerShell loads the highest version by default and you can request another with `Import-Module -RequiredVersion`. It also allows pinning and rollback: install `0.2.0`, find a problem and keep using `0.1.0` until it is fixed. A single flat folder could hold only one version at a time.

4. The module is cached in the session, so the old function body is still loaded. Ways forward: `Import-Module .\BrewOps\BrewOps.psd1 -Force` to reload; or start a new session (`powershell -NoProfile`), which also proves the module works without anything left over in your console.

5. Any three of: (a) PSResourceGet is a standalone module that does not depend on the PackageManagement framework or the NuGet provider, PowerShellGet v2 does; (b) the same commands and behaviour on Windows, Linux and macOS; (c) `-TrustRepository` on `Install-PSResource` replaces answering a prompt, and version ranges use NuGet syntax; (d) it supports more repository types (for example container registries and Azure Artifacts feeds) and is faster; (e) it handles modules and scripts as one resource type, with consistent cmdlet names (`Find-`, `Install-`, `Update-`, `Publish-`, `Save-`, `Uninstall-`). The motivating problem: on a fresh Windows PowerShell 5.1 machine `Install-Module` stops to install the NuGet provider (or fails with `Unable to find package provider 'NuGet'`).

6. Fix the string, bump the version, and publish the new one. Published versions are meant to be immutable: people and automation have pinned `0.1.0`, caches hold it, and a repository normally refuses a second publish of the same version. If the content under a version number can change, a version tells you nothing. A typo fix is backwards compatible and tiny: `0.1.1` (patch). Credit explaining why immutability matters for pinning.

7. Model answer:

   ```powershell
   Register-PSResourceRepository -Name BrewLocal -Uri C:\brewrepo -Trusted
   Publish-PSResource -Path .\BrewOps -Repository BrewLocal
   Install-PSResource -Name BrewOps -Version 0.1.0 -Repository BrewLocal -TrustRepository
   ```

   The folder `C:\brewrepo` must exist before registering. Credit `-Version` with an exact version and `-TrustRepository` or a trusted repository.

8. Any five of: who the publisher is and whether the project URL's source matches the package; a name one letter off a popular module; download count, age, version history and recent activity; license and description; dependencies in `RequiredModules`; Authenticode signature; presence of an install-time script; suspicious code patterns (`Invoke-Expression`, downloads, encoded commands, unexplained network calls). Safe way to read it: `Save-PSResource` into a temporary folder (it downloads without running the code), then read the files. Then pin the exact reviewed version and mirror it into a private repository.
