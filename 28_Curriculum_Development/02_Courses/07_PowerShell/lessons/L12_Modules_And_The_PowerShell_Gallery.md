---
id: C07-L12
course: C07
module: C07-M4
title: Modules and the PowerShell Gallery
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C07-L07]
environment: local
cost: "Free. No accounts and no paid services."
tools: ["Windows PowerShell 5.1 (examples recorded on build 5.1.26100.9711, Windows 11)", "PowerShell 7 current LTS (not installed on the authoring machine; statements about it are not executed)", "Microsoft.PowerShell.PSResourceGet 1.x (current stable when written; its commands were not run here)", "An Ubuntu Server 24.04 VM for the install-on-another-machine step"]
diagrams: [C07-D05]
labs: [C07-LAB12]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Modules and the PowerShell Gallery

## 1. Lesson introduction

By now you have a folder of useful functions: `Get-BrewOrderSummary`, a port checker, a token helper. They live in loose `.ps1` files. Colleagues copy them by e-mail, each copy drifts, and nobody knows which version is on the build server. When a function is renamed, three scripts break and nobody finds out until the nightly job fails.

A **module** is PowerShell's unit of packaging and distribution: a folder with code, a manifest that says what the code is called, which version it is, what it exports and what it needs, and a predictable place on disk so PowerShell can find it by name. Once code is a module you can version it, install it on a second machine with one command, update it deliberately, and roll it back. Modules are also what you download from the **PowerShell Gallery**, which means they are also **someone else's code running with your permissions**, so the lesson ends with how to decide whether to trust one.

You will build a `BrewOps` module with a Public/Private folder layout and a manifest, learn how PowerShell finds modules through `$env:PSModulePath`, then use **PSResourceGet** (the current package-management module for PowerShell) to publish the module to a private folder repository and install it elsewhere.

**The problem this lesson solves:** loose scripts cannot be versioned, found, installed or trusted consistently; a module with a manifest and a repository gives a team one tested, versioned copy of its automation.

## 2. Prerequisites

- C07-L07: advanced functions, parameters and pipeline input, which are what you will package. (The functions in the lab are given, so you can start even if yours differ.)
- C07-L01: knowing which PowerShell you are running (`$PSVersionTable`), since Windows PowerShell 5.1 and PowerShell 7 keep modules in different folders.
- Basic file and folder commands (`Get-ChildItem`, `Copy-Item`, `Join-Path`).

**Self-check:**
1. What does `$PSVersionTable.PSEdition` show on Windows PowerShell 5.1 and on PowerShell 7?
2. What is the difference between dot-sourcing a script (`. .\file.ps1`) and running it (`.\file.ps1`)?
3. What does `Export-ModuleMember` do, or what would you guess it does from its name?

## 3. Learning objectives

After this lesson you will be able to:

1. **Build** a script module with a manifest, exported functions and a semantic version.
2. **Install, update and pin** modules with PSResourceGet and **explain** how it replaces PowerShellGet v2.
3. **Publish** a module to a private repository and install it on another machine.
4. **Assess** the supply-chain risk of a Gallery module before trusting it.

## 4. Conceptual explanation

### 4.1 What a module is, and the module types

PowerShell recognises several module types:

| Type | What is in it | Typical file | Use |
|---|---|---|---|
| **Script module** | PowerShell functions | `.psm1` | Most team automation; this lesson |
| **Manifest module** | Only a manifest that gathers other modules or files | `.psd1` | Metadata, bundles, "meta modules" |
| **Binary module** | Compiled .NET cmdlets | `.dll` | Performance-critical or vendor tools (the Az modules) |
| **Dynamic module** | Created in memory with `New-Module` | none | Short-lived scoping tricks |

Two file extensions matter:

- **`.psm1`** is the *root module*: the code PowerShell runs when the module loads. It can hold functions directly or dot-source other files.
- **`.psd1`** is the **manifest**: a data file (a hashtable) describing the module. It holds no logic. PowerShell can read a manifest without running any of your code, which is what makes fast command discovery and safe inspection possible.

### 4.2 How PowerShell finds modules: `$env:PSModulePath`

`Import-Module BrewOps` works with a *name*. PowerShell searches each folder listed in the `PSModulePath` environment variable for a subfolder called `BrewOps`. On Windows PowerShell 5.1 the machine-level value on the authoring machine was:

```text
C:\Program Files\WindowsPowerShell\Modules
C:\WINDOWS\system32\WindowsPowerShell\v1.0\Modules
```

and a session also adds the current user's folder (`Documents\WindowsPowerShell\Modules`). PowerShell 7 uses different folders (`Documents\PowerShell\Modules` for the user on Windows, `~/.local/share/powershell/Modules` on Linux). Therefore a module installed for 5.1 is **not** automatically visible in 7. Both editions can also search each other's folders on Windows in some configurations, but you should not rely on that: install per edition.

Inside a module path entry, the layout is `<ModuleName>\<Version>\<files>`. Several versions can sit side by side, and PowerShell loads the highest unless you ask for another:

```text
...\Modules\BrewOps\0.1.0\BrewOps.psd1
...\Modules\BrewOps\0.2.0\BrewOps.psd1
```

**Auto-loading.** From PowerShell 3 on, calling a command from a module that is on the module path (for example `Get-BrewHealth`) imports the module on first use, without an explicit `Import-Module`. `Get-Command Get-BrewHealth` triggers the same discovery. The practical consequence: **put modules on the path and you rarely need `Import-Module`**; use it explicitly when developing (see 4.5) or when a script should fail early if the module is missing.

### 4.3 The manifest

`New-ModuleManifest` creates a `.psd1`. The keys that matter most:

| Key | Meaning | Rule of thumb |
|---|---|---|
| `RootModule` | The `.psm1` (or `.dll`) to load | Required for a script module |
| `ModuleVersion` | The version | Use semantic versioning (4.4) |
| `GUID` | Unique ID of the module | Generate once; never change it |
| `Author`, `Description` | Shown in listings and the Gallery | The Gallery requires a description |
| `PowerShellVersion` | Minimum engine version | `5.1` if you support Windows PowerShell |
| `CompatiblePSEditions` | `Desktop` (5.1) and/or `Core` (7+) | Declare both if you tested both |
| `FunctionsToExport` | The public functions | **List names explicitly**, not `*` |
| `CmdletsToExport`, `AliasesToExport`, `VariablesToExport` | The same for other member types | `@()` when none |
| `RequiredModules` | Modules that must be loaded first | Use `@{ModuleName='X'; ModuleVersion='1.2.0'}` to pin a minimum |
| `PrivateData.PSData` | Gallery metadata: `Tags`, `LicenseUri`, `ProjectUri`, `ReleaseNotes`, `Prerelease` | Fill in before publishing |

Recorded: the non-comment lines of a manifest created by `New-ModuleManifest` on Windows PowerShell 5.1 (the cmdlet writes many commented lines too, removed here):

```text
@{
RootModule = 'BrewOps.psm1'
ModuleVersion = '0.1.0'
CompatiblePSEditions = 'Desktop', 'Core'
GUID = '4190c55d-cdfd-4a29-8aeb-4fa3ad0f3624'
Author = 'Brewbase Ops'
CompanyName = 'Unknown'
Copyright = '(c) 2026 Brewbase Ops. All rights reserved.'
Description = 'Brewbase operations toolkit'
PowerShellVersion = '5.1'
FunctionsToExport = 'Get-BrewHealth'
CmdletsToExport = @()
AliasesToExport = @()
PrivateData = @{
    PSData = @{
    } # End of PSData hashtable
} # End of PrivateData hashtable
}
```

Why explicit `FunctionsToExport` matters: with `*`, PowerShell must load the module to learn what it contains, which slows command discovery and auto-loading, and a new function is public by accident. An explicit list is also a contract with your users.

### 4.4 Semantic versioning

Use `MAJOR.MINOR.PATCH`:

- **PATCH** (`0.1.0` to `0.1.1`): bug fix, no interface change.
- **MINOR** (`0.1.1` to `0.2.0`): new function or parameter, backwards compatible.
- **MAJOR** (`0.2.0` to `1.0.0`): a breaking change (removed function, renamed parameter, changed output type).

Versions below `1.0.0` signal "interface may still change". Pre-release versions use `Prerelease = 'beta1'` in `PSData`, giving `0.2.0-beta1`, which PSResourceGet treats as newer than `0.1.0` but not as the default for `Find-PSResource` unless `-Prerelease` is used. Once a version is published, **never change its contents**: publish a new version.

### 4.5 Developing a module: `Import-Module -Force`

A loaded module is cached in the session. If you edit a function and call it again, you still run the old copy. During development use:

```powershell
Import-Module .\BrewOps\BrewOps.psd1 -Force
```

`-Force` removes and reloads the module. A reliable habit is to test in a fresh process (`powershell -NoProfile -Command ...`) before you call something done, because a session may hide a bug (for example a function defined in your console that the module silently uses).

### 4.6 Folder layout and a tiny build step

The community convention, which this course uses:

```text
BrewOps\
  BrewOps.psd1          the manifest
  BrewOps.psm1          the root module
  Public\               one file per exported function
  Private\              helpers, not exported
  (optional) en-US\, Data\, Tests\
```

The root module dot-sources everything and exports only the Public names. Here is the file used in this lesson's lab:

```powershell
$public  = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Public')  -Filter *.ps1 -ErrorAction SilentlyContinue)
$private = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Private') -Filter *.ps1 -ErrorAction SilentlyContinue)
foreach ($file in $public + $private) { . $file.FullName }
Export-ModuleMember -Function $public.BaseName
```

Notes: `$PSScriptRoot` is the folder of the file being run, so the module works wherever it is installed. Dot-sourcing each file keeps functions in the module's scope. A one-file-per-function layout reads well in code review and merges cleanly.

A **build step** appears when the module grows: a script that concatenates the Public and Private files into one `.psm1` (faster to load, one file to sign) and fills `FunctionsToExport` from the file names. Tools like Sampler or ModuleBuilder automate this; for a small module a ten-line script is enough. You will keep a simple build in C07-L20.

## 5. Architecture and working principles

### 5.1 From source folder to installed module


```mermaid
%% C07-D05 Module layout and publishing flow
%% Used in: C07-L12. Alt text: A module folder with Public and Private function files, a root module file and a manifest is validated with Test-ModuleManifest, packed and published to a repository by Publish-PSResource, then found and installed on another machine by Find-PSResource and Install-PSResource, where it is auto-loaded from the module path.
flowchart LR
    subgraph SRC["Source folder BrewOps/"]
        PUB["Public/*.ps1\nexported functions"]
        PRI["Private/*.ps1\nhelpers"]
        PSM["BrewOps.psm1\ndot-sources files"]
        PSD["BrewOps.psd1\nversion, exports, requirements"]
    end
    PUB --> PSM
    PRI --> PSM
    PSM --> PSD
    PSD --> TEST["Test-ModuleManifest\nPester + PSScriptAnalyzer"]
    TEST --> PUBLISH["Publish-PSResource\n-Repository BrewLocal"]
    PUBLISH --> REPO[("Repository\nfolder or feed\nBrewOps.0.1.0.nupkg")]
    REPO --> FIND["Find-PSResource\nreview the code"]
    FIND --> INST["Install-PSResource\n-Version 0.1.0"]
    INST --> PATH["PSModulePath\nBrewOps/0.1.0/"]
    PATH --> USE["Auto-load on first\ncommand use"]
```

*Figure C07-D05: the life of a module from source folder to a command running on another machine.*

1. Function files live in `Public/` (exported) and `Private/` (internal helpers).
2. `BrewOps.psm1` dot-sources both folders and exports only the public names.
3. `BrewOps.psd1` records the version, the exports and the requirements.
4. Before release you validate the manifest and run the tests and the analyser (L13).
5. `Publish-PSResource` packs the folder into a versioned package and puts it in a repository.
6. On another machine, `Find-PSResource` shows what is there (read it before you trust it).
7. `Install-PSResource` writes the files to `PSModulePath/BrewOps/<version>/`.
8. The first use of any exported command auto-loads the module.

**Alt text:** A module folder with Public and Private function files, a root module file and a manifest is validated, packed and published to a repository, then found and installed on another machine, where it is auto-loaded from the module path.

### 5.2 PSResourceGet and why it replaced PowerShellGet v2

For years `Install-Module`, `Find-Module` and `Publish-Module` came from **PowerShellGet** (version 2.x), built on the older **PackageManagement** framework and a **NuGet provider**. That stack caused real problems: on a clean Windows PowerShell 5.1 machine the first `Install-Module` stops with a request to install the NuGet provider. On the authoring machine for this course the check `Get-PackageProvider NuGet -ListAvailable` returned `Unable to find package provider 'NuGet'`, and the in-box PowerShellGet was the very old 1.0.0.1.

**Microsoft.PowerShell.PSResourceGet** is the replacement. It is a module in its own right that does not depend on PackageManagement or the NuGet provider, works the same on Windows, Linux and macOS, and treats modules and scripts as "resources". It ships with PowerShell 7.4 and later and can be installed into Windows PowerShell 5.1 from the Gallery. Mapping the commands:

| PowerShellGet v2 | PSResourceGet | Note |
|---|---|---|
| `Find-Module` | `Find-PSResource` | `-Type Module` is the default filter |
| `Install-Module` | `Install-PSResource` | `-TrustRepository` instead of answering a prompt; `-Scope CurrentUser` default |
| `Update-Module` | `Update-PSResource` | |
| `Get-InstalledModule` | `Get-InstalledPSResource` | |
| `Uninstall-Module` | `Uninstall-PSResource` | |
| `Save-Module` | `Save-PSResource` | Download without installing (use it to review code) |
| `Publish-Module` | `Publish-PSResource` | |
| `Register-PSRepository` | `Register-PSResourceRepository` | |
| `Get-PSRepository` | `Get-PSResourceRepository` | |

Legacy `Install-Module` still exists in current PowerShell and many tutorials use it. Where you can, teach your scripts the new commands; where a machine has only PowerShellGet v2, expect the NuGet prompt. Do not mix: pick one tool per machine and stay with it, because modules installed by one are not always listed by the other's `Get-Installed...` command.

### 5.3 Repositories, trust and pinning

A **repository** is a source of packages. `PSGallery` (powershellgallery.com) is registered by default and is **untrusted**: PowerShell asks you to confirm each install from it. That prompt is a feature. A **private repository** can be a folder (or share), an Azure Artifacts feed, a container registry or another NuGet v2/v3 server. A folder repository is the simplest and is what the lab uses.

```powershell
Register-PSResourceRepository -Name BrewLocal -Uri C:\brewrepo -Trusted
Publish-PSResource -Path .\BrewOps -Repository BrewLocal
Find-PSResource -Name BrewOps -Repository BrewLocal
Install-PSResource -Name BrewOps -Version 0.1.0 -Repository BrewLocal -TrustRepository
```

`-Version` accepts an exact version or a NuGet range: `[1.0.0,2.0.0)` means "1.0.0 up to but not including 2.0.0". **Pinning** means writing the exact version you tested into your install script or `RequiredModules`, so a surprise update does not reach production. Update on purpose, in a test environment first, then change the pin.

## 6. Real-world engineering examples

**Scenario A: one toolkit, many servers.** The Brewbase platform team keeps `BrewOps` in Git. A pipeline runs the tests, builds the module and publishes version `0.4.2` to an internal feed. Servers install a pinned version with `Install-PSResource -Version 0.4.2`. When a bug is found, `0.4.3` is published and servers upgrade in waves. Without a module, each server would hold whichever copy of the script someone last pasted.

**Scenario B: the "just install it" module.** An engineer needs to parse YAML, searches the Gallery, and runs `Install-Module` on the first result. The module has 300 downloads, one release, an author with no other packages and a name one letter off a popular module. The review practice in 7.4 would have flagged all three. Typosquatting (a similar name) is the commonest abuse of any package registry, and PowerShell code runs with the full rights of whoever imports it.

**Scenario C: version drift.** Two build agents have different versions of a module because one was updated by hand. A script behaves differently on each; the failure is blamed on "flaky infrastructure". The fix: pin in a requirements file, install from a private repository in the image build, and log `Get-InstalledPSResource` output in the job.

**Scenario D: Windows PowerShell and PowerShell 7 side by side.** Some vendor modules work only in 5.1 (`CompatiblePSEditions = Desktop`). PowerShell 7 can load some of them through a compatibility layer (`Import-Module -UseWindowsPowerShell`), which runs them in a hidden 5.1 process and returns serialized objects. Your manifest's `CompatiblePSEditions` and `PowerShellVersion` are how you tell users what to expect.

## 7. Technical demonstration

Run on Windows PowerShell 5.1 (build 5.1.26100.9711). The PSResourceGet commands in 7.3 were **not run** because the module could not be installed on the authoring machine; everything in 7.1 and 7.2 was run.

### 7.1 Building the module

```powershell
New-Item -ItemType Directory BrewOps\Public, BrewOps\Private | Out-Null
Set-Content BrewOps\Public\Get-BrewHealth.ps1 'function Get-BrewHealth { [CmdletBinding()] param([string]$Name = "orders-api") [pscustomobject]@{ Service = $Name; Status = "Healthy" } }'
New-ModuleManifest -Path BrewOps\BrewOps.psd1 -RootModule BrewOps.psm1 -ModuleVersion 0.1.0 `
    -Guid (New-Guid) -Author 'Brewbase Ops' -Description 'Brewbase operations toolkit' `
    -PowerShellVersion 5.1 -CompatiblePSEditions Desktop, Core -FunctionsToExport 'Get-BrewHealth' `
    -CmdletsToExport @() -VariablesToExport @() -AliasesToExport @()
Test-ModuleManifest BrewOps\BrewOps.psd1 | Select-Object Name, Version, PowerShellVersion
```

```text
Name    Version PowerShellVersion
----    ------- -----------------
BrewOps 0.1.0   5.1
```

`Test-ModuleManifest` parses the manifest and checks that the root module and files exist; it returns the module info. A missing `RootModule` file, a bad GUID or an invalid version fails here, which is why it belongs in the build.

### 7.2 "Installing" by hand into a module path, and using the module

`Install-PSResource` does, in essence, one thing for a script module: it puts the folder in `<modulepath>\<Name>\<Version>`. You can do that by hand into a temporary path to see how discovery works:

```powershell
$dest = "$env:TEMP\psmp\BrewOps\0.1.0"
New-Item -ItemType Directory $dest -Force | Out-Null
Copy-Item BrewOps\* $dest -Recurse
$env:PSModulePath = "$env:TEMP\psmp;" + $env:PSModulePath
Get-Module BrewOps -ListAvailable | Select-Object Name, Version, ModuleType
Get-BrewHealth
Get-Command -Module BrewOps | Select-Object CommandType, Name, Version
```

```text
Name    Version ModuleType
----    ------- ----------
BrewOps 0.1.0   Script

Service    Status
-------    ------
orders-api Healthy

CommandType Name           Version
----------- ----           -------
   Function Get-BrewHealth 0.1.0
```

`Get-BrewHealth` ran without `Import-Module`: auto-loading found it through `PSModulePath`. `Get-Command -Module BrewOps` lists exactly one command; a private helper `ConvertTo-Slug` in the same module is **not** listed and calling it fails with "not recognized". Error text for a bad path:

```text
The specified module 'C:\...\nope.psd1' was not loaded because no valid module file was found in any module directory.
```

### 7.3 Publishing to a folder repository and installing elsewhere (not run)

```powershell
# On the build machine, PSResourceGet installed
New-Item -ItemType Directory C:\brewrepo | Out-Null
Register-PSResourceRepository -Name BrewLocal -Uri C:\brewrepo -Trusted
Publish-PSResource -Path .\BrewOps -Repository BrewLocal
Get-ChildItem C:\brewrepo            # expect BrewOps.0.1.0.nupkg
```

Copy `C:\brewrepo` to the Ubuntu VM (for example with `scp`) as `/home/brew/brewrepo`, then in `pwsh` there:

```powershell
Register-PSResourceRepository -Name BrewLocal -Uri /home/brew/brewrepo -Trusted
Find-PSResource -Name BrewOps -Repository BrewLocal
Install-PSResource -Name BrewOps -Repository BrewLocal -TrustRepository
Get-InstalledPSResource BrewOps
Get-BrewHealth
```

Expected: the package is found, installed under `~/.local/share/powershell/Modules/BrewOps/0.1.0`, and `Get-BrewHealth` returns the same object. Because the manifest declares `CompatiblePSEditions = Core, Desktop` and the function is portable, it works on both. (If a function used a Windows-only cmdlet it would install fine and fail at run time; that is the next lesson.)

### 7.4 Reviewing a Gallery module before you trust it

Download without importing, then read:

```powershell
Save-PSResource -Name SomeModule -Repository PSGallery -Path $env:TEMP\review -TrustRepository
Get-ChildItem $env:TEMP\review\SomeModule -Recurse -Include *.ps1, *.psm1, *.psd1
Select-String -Path $env:TEMP\review\SomeModule\*\*.ps*1 -Pattern 'Invoke-Expression|iex |DownloadString|FromBase64String|-EncodedCommand|Start-Process'
```

`Save-PSResource` does not run any module code. The `Select-String` line is a first filter, not a verdict: legitimate modules use `Start-Process` too. See 10 for the full checklist.

## 8. Hands-on lab

**C07-LAB12: Package the BrewOps module.** Tier `local` (the install-elsewhere step uses the Ubuntu VM), free, about 90 minutes.

Starting from `src\functions.ps1` (three loose functions), you will:

1. Run `setup.ps1`.
2. Split the functions into `Public\` and `Private\`, write `BrewOps.psm1`, and create `BrewOps.psd1` with version `0.1.0` and explicit exports.
3. Install the module into a private module path and import it in a fresh session.
4. Run `check.ps1`.
5. (Manual, needs PSResourceGet and the VM) Register a folder repository, publish, copy to the VM, install and run a command there.

`check.ps1` verifies the manifest with `Test-ModuleManifest`, the version, the exact exported function list, that the private helper is hidden, and that a clean child process can import the installed module and return the order summary.

**Automation level: partial.** `setup.ps1`, `solution.ps1`, `check.ps1` and `cleanup.ps1` are PowerShell and were run on Windows PowerShell 5.1 (first run: the starting state failed four checks, the solution passed all). Publishing and the Ubuntu step were not run; they are manual. Steps are in [LAB12](../labs/LAB12_Package_The_BrewOps_Module/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Install-Module` asks to install the NuGet provider, or `Unable to find package provider 'NuGet'` | Old PowerShellGet/PackageManagement on Windows PowerShell 5.1 | Install PSResourceGet instead, or install the provider once with `Install-PackageProvider NuGet -Scope CurrentUser` |
| Edited a function but the old behaviour remains | The module is cached in the session | `Import-Module .\BrewOps\BrewOps.psd1 -Force`, or start a new process |
| `The specified module '...' was not loaded because no valid module file was found` | Wrong path, or the folder name and version folder do not match the layout `Name\Version\Name.psd1` | Check `$env:PSModulePath` and the folder structure; `Get-Module -ListAvailable BrewOps` |
| Function not found after import | Not listed in `FunctionsToExport`, or `Export-ModuleMember` exports nothing | Compare `(Test-ModuleManifest ...).ExportedFunctions` with the Public folder |
| Everything is exported, including helpers | `FunctionsToExport = '*'` and no `Export-ModuleMember` | Use an explicit list |
| `Test-ModuleManifest` fails with a version or GUID error | Hand-edited manifest with a typo | Recreate with `New-ModuleManifest`/`Update-ModuleManifest`; versions are `1.2.3` format |
| Publish fails: "description is required" or "version already exists" | Metadata missing, or republishing the same version | Fill `Description`; bump `ModuleVersion` (published versions are immutable) |
| Installed on Ubuntu but the command fails with a Windows-only error | Code uses a Windows-only cmdlet or path | Test on both platforms (C07-L13) |
| Module installed for 5.1 but not found in 7 (or the reverse) | Separate module folders per edition | Install per edition; or `Import-Module -UseWindowsPowerShell` for a 5.1-only module |
| Two versions installed and the wrong one loads | Highest version loads by default | `Import-Module BrewOps -RequiredVersion 0.1.0`; uninstall the old one |

**Debugging approach.** (1) `Get-Module BrewOps -ListAvailable | Format-List Name, Version, Path` shows what PowerShell can see and where. (2) `Get-Command BrewOps\Get-BrewHealth` (module-qualified) proves which copy answers. (3) `Import-Module BrewOps -Verbose` lists what is imported. (4) Test in `powershell -NoProfile` or `pwsh -NoProfile` so your profile cannot help.

## 10. Best practices

- **Explicit exports.** List functions in `FunctionsToExport`; keep helpers private.
- **Semantic versions, immutable releases.** Never republish a version with changed contents.
- **Test the manifest in the build** with `Test-ModuleManifest`, and test the module in a fresh process.
- **Declare compatibility honestly.** `PowerShellVersion` and `CompatiblePSEditions` should reflect what you tested.
- **Pin versions in automation**, update on purpose, record `Get-InstalledPSResource` in job logs.
- **Use a private repository for internal modules**, and keep `PSGallery` untrusted so each install is a decision.
- **One function per file, comment-based help in every public function** (`Get-Help` output is part of your interface).
- **Do not run `Import-Module` of unreviewed code to inspect it.** Use `Save-PSResource` and read.

**Assessing the supply-chain risk of a Gallery module** (a checklist you can apply in ten minutes):

1. *Who publishes it?* Is the owner a known organisation or person with a history? Does the project URL point to a real repository whose source matches the package?
2. *Name check.* Is it one letter off a popular module (typosquatting)?
3. *Signals.* Download count, age, number of versions, recent activity, open issues. None proves safety; all low and brand new deserves extra care.
4. *License and description.* Present and sensible?
5. *Dependencies.* Look at `RequiredModules`; each dependency is another trust decision.
6. *Read the code.* Use `Save-PSResource`, then look for downloads, encoded commands, `Invoke-Expression`, registry or scheduled-task changes, and network calls the module has no reason to make. Check for an install-time script.
7. *Signature.* Is it Authenticode-signed by a publisher you recognise? (Signing is covered in C07-L19.)
8. *Pin and mirror.* Pin the exact version you reviewed, and copy it into your private repository so a later malicious update on the Gallery cannot reach you.
9. *Least privilege.* Run automation that imports third-party code as an account with only the rights it needs.

## 11. Knowledge check

Answers are in `exercises/L12_answers.md`.

1. **Multiple choice.** Which file holds the module's metadata (version, exported functions, required modules)?
   a) `BrewOps.psm1`  b) `BrewOps.psd1`  c) `BrewOps.ps1xml`  d) `Public\Get-BrewHealth.ps1`
2. **Multiple choice.** A module's manifest says `FunctionsToExport = '*'`. What is the main drawback?
   a) The module cannot be published  b) PowerShell must load the module to discover its commands, and any new function becomes public by accident  c) Functions run slower  d) The version is ignored
3. **Conceptual.** Explain why the installed layout is `BrewOps\0.1.0\BrewOps.psd1` rather than `BrewOps\BrewOps.psd1`, and what that allows.
4. **Scenario.** You edit `Get-BrewHealth` and rerun it in the same console, but the output is unchanged. Give the cause and two ways to proceed.
5. **Conceptual.** Name three practical differences between PowerShellGet v2 (`Install-Module`) and PSResourceGet (`Install-PSResource`), and say which problem on a fresh Windows PowerShell 5.1 machine motivated the change.
6. **Scenario.** You publish `BrewOps` version `0.1.0`, notice a typo in a message string, and edit the file in the repository. What should you do to ship the fix, and why not republish `0.1.0`? What version number is appropriate?
7. **Practical.** Write the commands to register a trusted folder repository `BrewLocal` at `C:\brewrepo`, publish the module in `.\BrewOps` to it and install exactly version `0.1.0` from it.
8. **Scenario.** A colleague wants to install a Gallery module you have never heard of. List five checks you would make before approving, and one safe way to read its code first.

## 12. Practical assignment

**Package the Brewbase toolkit.** Starting from the loose functions provided by `setup.ps1`:

1. Create a `BrewOps` module folder with `Public\`, `Private\`, `BrewOps.psm1` and `BrewOps.psd1`.
2. The manifest must have version `0.1.0`, an author, a description, `PowerShellVersion 5.1`, `CompatiblePSEditions` of `Desktop` and `Core`, and an explicit `FunctionsToExport` of exactly the two public functions.
3. Install it into a private module path and prove it works in a fresh process.
4. Write `PUBLISHING.md` (at least 100 words) showing the exact PSResourceGet commands to publish to a folder repository and install on the Ubuntu VM, and a review checklist (at least five items) for a Gallery module.

**Acceptance criteria:** `check.ps1` passes (manifest valid, version 0.1.0, exports exactly `Get-BrewOrderSummary` and `Test-BrewPort`, private helper hidden, installed module returns the summary `CANCELLED=1;PAID=2;PENDING=1`). `PUBLISHING.md` is reviewed by a person. Hints: `exercises/L12_hints.md`. Solution: `exercises/L12_solution.md`.

## 13. Lesson summary

- A module is a folder with code plus a **manifest** (`.psd1`) that PowerShell can read without running the code.
- `$env:PSModulePath` lists where PowerShell looks; the layout is `<Name>\<Version>\`; modules auto-load on first use of a command.
- Use explicit `FunctionsToExport`, semantic versions and immutable releases.
- `Import-Module -Force` reloads during development; test in a fresh process.
- **PSResourceGet** (`Find-/Install-/Update-/Publish-PSResource`) replaces PowerShellGet v2 and avoids the NuGet-provider problem; a **folder repository** is enough for a private feed.
- A Gallery module is third-party code with your rights: check the owner, name, signals, dependencies and source, read it with `Save-PSResource`, and pin what you reviewed.

**Next:** C07-L13 tests the module with Pester and PSScriptAnalyzer and finds out why it fails on Linux.

## 14. Further learning

- PowerShell documentation (Microsoft): the module authoring pages (`about_Modules`, manifests) and the PSResourceGet overview. https://learn.microsoft.com/en-us/powershell/
- PowerShell 101 (free online book): module basics for newcomers. https://learn.microsoft.com/en-us/powershell/scripting/learn/ps101/00-introduction
- Windows Server documentation (Microsoft): background for module paths and offline repositories on servers. https://learn.microsoft.com/en-us/windows-server/
