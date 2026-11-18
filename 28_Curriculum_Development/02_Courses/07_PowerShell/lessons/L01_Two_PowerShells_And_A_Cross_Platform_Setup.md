---
id: C07-L01
course: C07
module: C07-M1
title: Two PowerShells and a cross-platform setup
level: beginner
type: hands-on
estimated_minutes: 120
prerequisites: [C01-L03]
environment: local-vm
cost: "Free. No accounts and no paid services."
tools: ["Windows PowerShell 5.1 (in-box; examples recorded on build 5.1.26100.9711)", "PowerShell 7 current LTS (record the exact version you install)", "winget 1.x on Windows; apt on Ubuntu Server 24.04 (VM or WSL2)", "Visual Studio Code with the PowerShell extension"]
diagrams: [C07-D01]
labs: [C07-LAB01]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Two PowerShells and a cross-platform setup

## 1. Lesson introduction

A Brewbase operations engineer joins a team and is handed a folder of scripts. Half of them start with `powershell.exe`, a few say `pwsh`, one was written "for the new PowerShell" and fails on the Windows jump host with an error about an unknown operator, and another one works on the Windows jump host but crashes on the Ubuntu build agent because it calls `Get-WmiObject`. Everybody on the team calls all of it "PowerShell". They are not wrong, but there are really **two products** with the same family name, and mixing them up is the most common reason a script that "worked yesterday" fails today.

**Windows PowerShell 5.1** is the version that is installed in every supported Windows. It runs on the old, Windows-only .NET Framework and it only receives security fixes. **PowerShell 7** is a separate, open-source, cross-platform program that runs on the modern .NET, installs beside Windows PowerShell and gets new features and a published support calendar. This course teaches PowerShell 7 and points out every place where 5.1 behaves differently, because as an operations engineer you will meet both on the same Windows server for years.

In this lesson you will learn how the two editions differ, how to install PowerShell 7 on Windows and on Ubuntu 24.04, how to set up Visual Studio Code, a profile and the PSReadLine editing features, and how to choose the right edition for a given machine and write the decision down. The lab has you run one diagnostic script in each shell and compare the reports.

**The problem this lesson solves:** "PowerShell" is ambiguous. Before you write a line of automation you need to know which PowerShell runs it, where it is installed, whether it is still supported, and which of your scripts and modules it can run.

## 2. Prerequisites

- [C01-L03](../../01_IT_Fundamentals/lessons/L03_Operating_Systems_The_Software_In_Charge.md) (operating systems) or equivalent: you can open a terminal, run a command with an argument, and explain what a file path and an environment variable are.
- A Windows 10 or 11 machine is assumed for the Windows steps. macOS and Linux learners can follow the PowerShell 7 parts and skip the Windows PowerShell 5.1 parts.
- For the lab: either an Ubuntu 24.04 VM or WSL2 with Ubuntu. If you have neither, you can still do the Windows half.

**Self-check:**

1. What is the difference between a terminal and a shell? (The terminal is the window that shows text; the shell is the program inside it that reads your commands and runs them.)
2. What does the PATH environment variable do? (It lists the folders the shell searches, in order, when you type a command name without a full path.)
3. Why can a command that works on one computer fail on another with the same operating system? (Different installed programs or versions, different settings, different permissions.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the differences between Windows PowerShell 5.1 and PowerShell 7 in runtime, platform, compatibility and support.
2. Install PowerShell 7 on Windows with winget and on Ubuntu 24.04 from the Microsoft package repository.
3. Configure Visual Studio Code with the PowerShell extension, a profile and PSReadLine history.
4. Choose the right PowerShell edition and version for a given environment and record the choice.

## 4. Conceptual explanation

### 4.1 PowerShell in brief: from a Windows component to a cross-platform tool

PowerShell is two things at once: an **interactive shell** (you type commands) and a **scripting language** (you save commands in `.ps1` files). It was created at Microsoft in the mid-2000s to give Windows administrators something better than text-only batch files. Its central idea, which L02 will explore, is that commands exchange **objects** instead of lines of text.

The family tree you need to know is short:

| Name | Years | Runs on | Notes |
|---|---|---|---|
| Windows PowerShell 1.0 to 5.1 | 2006 to 2016 | Windows only, .NET Framework | Version 5.1 is the last one. It is a Windows component: it ships in the operating system, is serviced with Windows, and gets security and reliability fixes but **no new features**. |
| PowerShell Core 6.x | 2018 to 2019 | Windows, Linux, macOS, .NET Core | First cross-platform, open-source release. Short-lived; you will rarely meet it today. |
| PowerShell 7.x | 2020 onward | Windows, Linux, macOS, current .NET | The successor of both. "Core" was dropped from the name. This is the product you install, update and learn. |

Windows PowerShell 5.1 is called the **Desktop** edition and PowerShell 7 is called the **Core** edition. The word is stored in `$PSVersionTable.PSEdition`, and modules can declare which editions they support. Do not read "Core" as "cut down": PowerShell 7 is the more capable shell, but it is built on a different runtime and therefore cannot load every old module.

### 4.2 Two programs, two names, side by side

Because they are separate programs, they have different executable names. That is how you tell them apart in a script, a scheduled task or a shortcut.

| | Windows PowerShell 5.1 | PowerShell 7 |
|---|---|---|
| Executable | `powershell.exe` | `pwsh` (`pwsh.exe` on Windows) |
| Typical location on Windows | `C:\Windows\System32\WindowsPowerShell\v1.0\` | `C:\Program Files\PowerShell\7\` (the exact folder depends on the package type) |
| Runtime | .NET Framework 4.x | .NET (current; see section 4.3) |
| `$PSVersionTable.PSEdition` | `Desktop` | `Core` |
| Platforms | Windows | Windows, Linux, macOS (including ARM) |
| New features | None | Yes, with every release |
| Installed by | Windows itself | You (winget, MSI, apt, Homebrew, package manager) |

The folder name `v1.0` in the 5.1 path is a historical accident: it never changed, so the 5.1 binary lives in a folder that says 1.0. Do not use the folder name to learn the version. Always ask the running shell: `$PSVersionTable`.

On this authoring machine (Windows 11) the 5.1 shell reports the following. Your build number will differ.

```powershell
# Windows PowerShell 5.1 (run in powershell.exe)
$PSVersionTable
```

```text
Name                           Value
----                           -----
PSVersion                      5.1.26100.9711
PSEdition                      Desktop
PSCompatibleVersions           {1.0, 2.0, 3.0, 4.0...}
BuildVersion                   10.0.26100.9711
CLRVersion                     4.0.30319.42000
WSManStackVersion              3.0
PSRemotingProtocolVersion      2.3
SerializationVersion           1.1.0.1
```

`CLRVersion 4.0.30319.42000` is the .NET Framework runtime. On PowerShell 7 that line is replaced by keys such as `Platform`, `OS` and `GitCommitId`, and `PSEdition` is `Core`. The very important thing to notice is that **`PSVersion` is a number you can compare in code** (see section 7).

Installing PowerShell 7 does **not** replace or upgrade Windows PowerShell 5.1. Both live on the machine, with separate profiles (section 4.6), separate module folders (4.5) and separate configuration. This is called **side-by-side** installation, and it is what makes upgrading safe: nothing that already calls `powershell.exe` is touched.

```mermaid
%% C07-D01 Windows PowerShell 5.1 and PowerShell 7 side by side
%% Used in: C07-L01. Alt text: Two columns on one Windows machine. The left column shows Windows PowerShell 5.1 (powershell.exe, Desktop edition, .NET Framework, in-box, security fixes only). The right column shows PowerShell 7 (pwsh.exe, Core edition, .NET, installed beside it, regular releases, also available on Linux and macOS). A dashed arrow shows the Windows PowerShell compatibility layer from 7 to 5.1 for modules that only load in 5.1.
flowchart LR
    subgraph WIN["One Windows machine"]
        direction LR
        subgraph PS5["Windows PowerShell 5.1"]
            direction TB
            E5["powershell.exe in System32 WindowsPowerShell v1.0"]
            R5[".NET Framework 4.x, PSEdition Desktop"]
            M5["Modules: in-box Windows modules, older vendor modules"]
            S5["Support: ships with Windows, security fixes only"]
            E5 --> R5 --> M5 --> S5
        end
        subgraph PS7["PowerShell 7"]
            direction TB
            E7["pwsh.exe in Program Files PowerShell 7"]
            R7[".NET (current), PSEdition Core"]
            M7["Modules: PSResourceGet, Az, Pester 5, cross-platform modules"]
            S7["Support: LTS and stable releases with end-of-support dates"]
            E7 --> R7 --> M7 --> S7
        end
        M7 -. "Import-Module -UseWindowsPowerShell (compatibility session)" .-> M5
    end
    L["Linux and macOS hosts"] --> E7
    classDef old fill:#fde68a,stroke:#92400e,color:#1c1917
    classDef new fill:#bbf7d0,stroke:#166534,color:#1c1917
    class E5,R5,M5,S5 old
    class E7,R7,M7,S7 new
```

*Figure C07-D01. The two editions on one Windows machine: amber is Windows PowerShell 5.1, green is PowerShell 7, and the dashed line is the compatibility layer.*

How to read it:

1. The big box is one Windows machine; both shells are installed on it at the same time.
2. The left column is the in-box Windows PowerShell 5.1: its executable, runtime, modules and support story, from top to bottom.
3. The right column is PowerShell 7 with the same four facts. It is the only one of the two that exists on Linux and macOS, shown by the arrow from the bottom-left box.
4. The dashed arrow is the Windows PowerShell compatibility layer (section 4.5): PowerShell 7 can borrow a module from 5.1 when no 7-native version exists.

**Alt text:** two side-by-side columns for PowerShell 5.1 and PowerShell 7 listing executable, runtime, modules and support, with a dashed compatibility arrow from 7 to 5.1 and a Linux and macOS box feeding PowerShell 7 only.

### 4.3 The release model: LTS, stable and support dates

PowerShell 7 ships two kinds of release.

- **LTS (long-term support)** releases are supported for about three years. They are meant for production automation that should not change underneath you.
- **Stable** (current) releases carry the newest features and are supported for a much shorter time, ending shortly after the next release appears.

Each 7.x line is built on a specific .NET version, so a new line usually means a new runtime. Version numbers are `major.minor.patch`; patch releases (for example 7.6.10) contain fixes only.

Support dates matter operationally: a version that is out of support receives no security fixes, and an auditor or a platform team will ask you for the version you run. Two facts from the time this lesson was written (2026-11-16), which you must re-check against the official support lifecycle page before relying on them:

- **PowerShell 7.4 LTS reached end of support in November 2026.** Scripts and images that still pin 7.4 should move to a supported line.
- The package list on the authoring machine's `winget` showed **7.7.0** (a stable release dated 2026-11-10) and the **7.6.x** line (7.6.10 dated 2026-11-10), with 7.6 being the LTS line at the time of writing. The GitHub release list showed the same builds.

**Rule for this course and for your own work:** use the current **LTS** release for production scripts, record the exact version (`$PSVersionTable.PSVersion`) in your lab notes and in any runbook, and plan an upgrade before its end-of-support date. Windows PowerShell 5.1 has a different story: it is part of Windows, so it is supported for as long as the Windows version that contains it, and it receives no feature work.

### 4.4 What differs between 5.1 and 7 that can break a script

Most day-to-day commands (`Get-Process`, `Get-ChildItem`, `Where-Object`) behave the same. The differences that bite are these:

| Area | Windows PowerShell 5.1 | PowerShell 7 |
|---|---|---|
| Platforms | Windows only | Windows, Linux, macOS |
| Default text file encoding for `Set-Content`, `Out-File`, `>` | Windows ANSI code page, or UTF-16 for `Out-File` and `>` | UTF-8 **without** a byte-order mark |
| Aliases `curl` and `wget` | Exist (they point at `Invoke-WebRequest`) | Removed in 7, so a real `curl` program is found when one is installed |
| Windows-only commands | Present, for example `Get-WmiObject`, `Get-EventLog`, `Out-GridView` | `Get-WmiObject` and `Get-EventLog` are gone (use `Get-CimInstance`, `Get-WinEvent`); some Windows-only commands exist only on Windows |
| Language features | No ternary `?:`, no `??`, no `&&` and `||` chaining, no `ForEach-Object -Parallel` | All of these exist (L04 and L05) |
| Workflows, `Add-PSSnapin` | Present (workflows deprecated) | Removed |
| Module path | Windows PowerShell folders | Own folders, plus a compatibility path to the Windows PowerShell ones on Windows |
| Web cmdlets | `Invoke-WebRequest` needs `-UseBasicParsing` on machines without the Internet Explorer engine | No Internet Explorer dependency |

The encoding row is the quietest source of damage: a file written by a 5.1 script and read by a 7 script (or by a Linux tool) can show corrupted characters. You will see the effect in the lab: the report records the first byte that `Set-Content` writes for the letter e with an acute accent (code point U+00E9). It is `E9` (one byte, Windows-1252) in Windows PowerShell 5.1 and `C3` (the start of the two-byte UTF-8 sequence `C3 A9`) in PowerShell 7.

The `curl` and `wget` row has a second effect. In 5.1, `curl https://example.com` runs `Invoke-WebRequest` and returns an **object**, not the raw text and not the real `curl` program; flags like `-o` that you copied from a Linux tutorial then fail confusingly. The alias exists on this machine:

```powershell
# Windows PowerShell 5.1
Get-Alias ls, curl, wget, cat | Format-Table Name, Definition -AutoSize
```

```text
Name Definition
---- ----------
ls   Get-ChildItem
curl Invoke-WebRequest
wget Invoke-WebRequest
cat  Get-Content
```

In PowerShell 7 on Linux and macOS these aliases are not defined at all, so `ls` and `cat` run the real operating-system programs, which print text instead of objects (L03 returns to this). Scripts should always use full cmdlet names such as `Get-ChildItem` so that they mean the same thing everywhere.

### 4.5 Compatibility: modules that only load in 5.1

A **module** is a package of commands. Many modules in the Windows world (older vendor modules, some management modules) were built for the .NET Framework and only work in Windows PowerShell 5.1. When you use PowerShell 7 on Windows you have three outcomes:

1. The module is compatible with the Core edition and just loads. This is true for most modern modules.
2. The module declares that it only supports the Desktop edition. PowerShell 7 can load it through the **Windows PowerShell compatibility layer**: `Import-Module <name> -UseWindowsPowerShell`. Behind the scenes PowerShell 7 starts a hidden Windows PowerShell 5.1 process, imports the module there and gives you proxy commands that call into it, much like remoting.
3. The module cannot be used at all (it needs a Windows-only technology that is absent on Linux).

Because the commands in outcome 2 run in another process, their output is **deserialized**: you get objects with the properties but without their methods. A script that calls `.Stop()` on such an object fails. Treat the compatibility layer as a bridge while you wait for a native 7 module, not as a permanent design. In the lab report you do not need it; you only need to know it exists and where its limits are.

You can see where each shell looks for modules in the `PSModulePath` environment variable. On the authoring machine, Windows PowerShell 5.1 shows three folders: the user module folder under Documents, `Program Files\WindowsPowerShell\Modules` and the system folder under `System32`.

```powershell
# Windows PowerShell 5.1
$env:PSModulePath -split ';'
```

```text
C:\Users\<you>\Documents\WindowsPowerShell\Modules
C:\Program Files\WindowsPowerShell\Modules
C:\WINDOWS\system32\WindowsPowerShell\v1.0\Modules
```

PowerShell 7 has its own equivalents (for example `Documents\PowerShell\Modules`) and, on Windows, also appends the Windows PowerShell system folder so that compatible in-box modules are found. On Linux the separator is `:` not `;`, which is why portable scripts use `[IO.Path]::PathSeparator`.

### 4.6 Profiles and PSReadLine

A **profile** is a script that the shell runs at start-up for an interactive session. It is where you put your aliases, helper functions, colours and prompt. PowerShell has up to four profile files per edition, and the variable `$PROFILE` holds them. Windows PowerShell 5.1 and PowerShell 7 each have **their own** profile folders, so editing one does not affect the other.

```powershell
# Windows PowerShell 5.1
$PROFILE | Select-Object AllUsersAllHosts, AllUsersCurrentHost, CurrentUserAllHosts, CurrentUserCurrentHost | Format-List
```

```text
AllUsersAllHosts       : C:\Windows\System32\WindowsPowerShell\v1.0\profile.ps1
AllUsersCurrentHost    : C:\Windows\System32\WindowsPowerShell\v1.0\Microsoft.PowerShell_profile.ps1
CurrentUserAllHosts    : C:\Users\<you>\Documents\WindowsPowerShell\profile.ps1
CurrentUserCurrentHost : C:\Users\<you>\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1
```

When you type `$PROFILE` on its own you get the last one, the "current user, current host" file, which is the one you normally edit. "Host" is the program that hosts the engine: the console (`ConsoleHost`), Visual Studio Code's terminal, or the old ISE each have their own file name for the host-specific profile. The files do not exist until you create them; `Test-Path $PROFILE` returns `False` on a fresh machine (it did on the authoring machine). In PowerShell 7 the folder is `Documents\PowerShell` on Windows and `~/.config/powershell` on Linux and macOS.

Three cautions about profiles:

- A profile runs **only in interactive sessions that load it**. Scheduled tasks, CI jobs and remote sessions usually run with `-NoProfile`, so a script must never depend on something your profile defines. Put commands the script needs in the script or a module.
- A slow profile slows every new terminal. Keep it small.
- When Documents is redirected to OneDrive or a network share, the profile path points there. A missing or blocked network path makes the shell start with errors.

**PSReadLine** is the module that provides command-line editing: coloured syntax, multi-line editing, search through history and, in recent versions, predictions. It loads automatically in interactive sessions. On the authoring machine Windows PowerShell 5.1 has PSReadLine **2.0.0** in-box, which has history but **no predictions** (the property `PredictionSource` does not exist in that version). PowerShell 7 ships a newer PSReadLine with **predictive IntelliSense**: as you type, a grey suggestion from your history (and, with plug-ins, from other sources) appears and you press the right arrow or End to accept it.

```powershell
# Windows PowerShell 5.1 (interactive or after Import-Module PSReadLine)
$o = Get-PSReadLineOption
$o.HistorySavePath
$o.MaximumHistoryCount
$o.PSObject.Properties.Name -contains 'PredictionSource'
```

```text
C:\Users\<you>\AppData\Roaming\Microsoft\Windows\PowerShell\PSReadLine\ConsoleHost_history.txt
4096
False
```

The history file is plain text. That is useful (the Up arrow and Ctrl+R work across sessions) and a risk: anything you type, including a password you pass on a command line by mistake, is saved there. Habit: never put secrets in command lines, and know where the file is.

### 4.7 Editors, terminals and the retired ISE

For anything longer than a one-liner use **Visual Studio Code** with the **PowerShell extension** (published by Microsoft, identifier `ms-vscode.powershell`). It gives you syntax checking, IntelliSense, a debugger with breakpoints, an integrated console and a choice of which PowerShell runs your code (command palette, "PowerShell: Show Session Menu"). It runs on Windows, Linux and macOS, which is why it is the editor this course uses. The extension was already installed on the authoring machine (version of VS Code 1.146.0).

The **Windows PowerShell ISE** is the older Windows-only editor. It only hosts Windows PowerShell 5.1, receives no new features and is not available on Server Core or on other operating systems. Keep using it if a legacy procedure demands it, but write new work in VS Code.

**Windows Terminal** is a modern terminal application (a window with tabs). It is not a shell: it hosts one. After you install PowerShell 7 it adds a "PowerShell" profile beside "Windows PowerShell", and you can choose which opens by default. Using it is optional, but being able to see both shells in tabs makes comparing them easy.

### 4.8 What changed: the PowerShell 2.0 engine is gone

Windows PowerShell 5.1 could once start an older **2.0 engine** with `powershell.exe -Version 2`. Attackers liked it because the 2.0 engine lacks modern logging and security features, so Microsoft deprecated it and removed it from current Windows releases. On a current Windows 11 the request is answered by the normal shell, with a one-line notice. This is what happened on the authoring machine:

```powershell
# run from any shell on Windows 11
powershell.exe -Version 2 -NoProfile -Command '$PSVersionTable.PSVersion.ToString()'
```

```text
PowerShell 2.0 has been deprecated. Using default PowerShell instead.
5.1.26100.9711
```

If an old tutorial tells you to use `-Version 2` to run an old script, or tells you to enable the "Windows PowerShell 2.0" optional feature, treat it as obsolete advice: fix the script for 5.1 or 7 instead. If you maintain a scheduled task that passes `-Version 2`, remove the switch and test it.

## 5. Architecture and working principles

### 5.1 How a command finds its PowerShell

Typing `pwsh` or `powershell` does the same thing as any other command: the operating system searches the folders in `PATH`, in order, and runs the first match. Three consequences follow.

1. **Installing PowerShell 7 adds `pwsh` to PATH, but your existing terminal has the old PATH.** Open a new terminal after installing.
2. **A script run by something else (Task Scheduler, a CI job, a service) uses whatever command line that tool contains.** A scheduled task that runs `powershell.exe -File backup.ps1` will run in 5.1 forever, whatever you install. To move it to 7 you change the command to `pwsh -File backup.ps1`, and you test it.
3. **A script cannot choose its own host once it is running**, but it can refuse to run in the wrong one. The `#Requires` comment does that:

   ```powershell
   #Requires -Version 7.0
   ```

   A script whose first lines contain it stops with a clear error in an older host. See section 7 for the real message.

### 5.2 Installing PowerShell 7 on Windows

Three ways, in order of preference for a workstation or a server you manage by hand:

**winget** (the Windows package manager, part of current Windows 10 and 11):

```powershell
# Windows (any shell). Not executed on the authoring machine, see the verification note below.
winget search --id Microsoft.PowerShell
winget install --id Microsoft.PowerShell --source winget
```

`--id` selects the exact package (a name search can match several), and `--source winget` avoids the Microsoft Store source. The package list shows stable builds and, if you ask for them with `--versions`, older ones. On the authoring machine `winget show --id Microsoft.PowerShell --source winget` reported version **7.7.0**, release date 2026-11-10, installer type MSIX. To pin an LTS line instead of the newest stable, use `--version`, for example `winget install --id Microsoft.PowerShell --version 7.6.10 --source winget`, or choose the LTS MSI from the official releases page.

**MSI package** from the PowerShell releases page on GitHub: a normal Windows installer. Its options let you add PowerShell to PATH, add the "Open here" shell menu entries, and enable PowerShell remoting and Microsoft Update at install time. This is the usual choice for servers, because the MSI can be deployed with your software-distribution tool with command-line options.

**ZIP archive** with no installer: you extract it to a folder and run `pwsh.exe` from there. Useful for testing a version without touching the system, but it is not serviced by Windows Update or winget, so do not use it for production.

After installing, verify in a **new** terminal:

```powershell
pwsh -NoProfile -Command '$PSVersionTable.PSVersion; $PSVersionTable.PSEdition'
```

Expected on PowerShell 7 (the version is the one you installed; this block is an illustration, not a recorded run):

```text
Major  Minor  Patch  PreReleaseLabel BuildLabel
-----  -----  -----  --------------- ----------
7      6      10
Core
```

`-NoProfile` starts the shell without loading your profile, so that you see the plain behaviour; scripts in automation should nearly always use it. `-Command` runs the quoted text and exits.

### 5.3 Installing PowerShell 7 on Ubuntu 24.04

Ubuntu does not ship PowerShell. Microsoft publishes a package repository, and you register it with a small `.deb` file. The commands below follow Microsoft's documented procedure for Ubuntu; they need `sudo` and an Internet connection, and they were **not executed on the authoring machine**, so check the current instructions on the PowerShell documentation site before you rely on them.

```bash
# Ubuntu Server 24.04 (Bash). Run as a user with sudo.
sudo apt-get update
sudo apt-get install -y wget apt-transport-https software-properties-common
source /etc/os-release
wget -q "https://packages.microsoft.com/config/ubuntu/${VERSION_ID}/packages-microsoft-prod.deb"
sudo dpkg -i packages-microsoft-prod.deb
rm packages-microsoft-prod.deb
sudo apt-get update
sudo apt-get install -y powershell
pwsh -NoProfile -Command '$PSVersionTable.PSVersion'
```

What each part does: `source /etc/os-release` loads the variable `VERSION_ID` (24.04) so the URL matches your release; the downloaded `.deb` adds Microsoft's repository and its signing key to apt; the final `apt-get install` then installs the package named `powershell`, whose program is `pwsh`. Because it comes from an apt repository, `sudo apt-get update && sudo apt-get upgrade` also updates PowerShell, with the rest of your system. That is a major advantage over downloading a `.deb` by hand.

On **macOS**, Homebrew installs it with `brew install --cask powershell`, and `pwsh` starts it. On **WSL2**, treat the Ubuntu distribution exactly like an Ubuntu server and use the commands above inside it.

Verification note: if the repository file is missing for your release, `apt` reports "Unable to locate package powershell". The usual cause is an unsupported Ubuntu version or a skipped `apt-get update`.

### 5.4 Configuring Visual Studio Code

1. Install Visual Studio Code from its official download page (on Windows, `winget install --id Microsoft.VisualStudioCode` also works).
2. Install the extension, either from the Extensions view (search "PowerShell", publisher Microsoft) or from a terminal:

   ```powershell
   code --install-extension ms-vscode.powershell
   code --list-extensions | Select-String powershell
   ```

   The second command printed `ms-vscode.powershell` on the authoring machine, where the extension was already installed.
3. Open or create a `.ps1` file. The status bar at the bottom right shows the active PowerShell session; click it, or use "PowerShell: Show Session Menu", to switch between Windows PowerShell 5.1 and PowerShell 7.
4. Run the current line or selection with **F8**, and the whole file with **F5**. Set a breakpoint by clicking in the left margin and press F5 to debug (L08 returns to this).
5. In the settings, search "PowerShell: Code Formatting Preset" to pick the brace style the code formatter applies. A team should agree one.

The extension reports problems as you type with the PSScriptAnalyzer rules (L13 uses the same analyser from the command line).

### 5.5 Creating a profile and setting up PSReadLine

The profile file does not exist yet, so create it, with its folders, and open it in VS Code. `New-Item -Force` creates missing folders, but on a file that already exists it would **empty** the file, so the `Test-Path` guard below matters:

```powershell
# Any PowerShell edition. Creates the CURRENT edition's profile file only if it is missing.
if (-not (Test-Path -LiteralPath $PROFILE)) {
    New-Item -ItemType File -Path $PROFILE -Force | Out-Null
}
code $PROFILE
```

A starter profile, with comments about each line:

```powershell
# $PROFILE (current user, current host). Keep it small; scripts must never rely on it.
$env:C07_PROFILE_MARKER = 'brewbase-c07'          # lab marker: proves the profile loaded

# Shorter, still readable alias for a command you type often.
Set-Alias -Name gs -Value Get-Service

# PSReadLine behaviour (PowerShell 7 and PSReadLine 2.1 or later).
if ((Get-Module PSReadLine) -and (Get-PSReadLineOption).PSObject.Properties['PredictionSource']) {
    Set-PSReadLineOption -PredictionSource History           # grey suggestions from history
    Set-PSReadLineOption -PredictionViewStyle ListView        # show several matches as a list
}
# Up and Down arrows search history for what you have already typed.
Set-PSReadLineKeyHandler -Key UpArrow   -Function HistorySearchBackward
Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward
```

The `if` is there for portability: in Windows PowerShell 5.1 with the in-box PSReadLine 2.0.0, `PredictionSource` does not exist (verified above), and an unguarded `Set-PSReadLineOption -PredictionSource` would print an error at every start. `HistorySearchBackward` does a prefix search: type `Get-Pr` and press Up to see only history lines that start with it. The key handlers are only valid where PSReadLine is loaded, which is why a profile is the right place for them and a script is not.

`Set-Alias gs` above shows the rule of aliases: they are for **interactive** convenience. Never use your own aliases inside a script, because the next person (or the CI agent) does not have them.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about real companies.

**Example 1: the jump host that still runs 5.1.** Brewbase has a Windows Server jump host used by the on-call engineer. Its scheduled tasks call `powershell.exe`, and the monitoring agent runs scripts with the in-box shell. The engineer installs PowerShell 7 beside it for new work and leaves the old tasks alone. Over the next quarter each task is tested with `pwsh` and switched when it passes. Nothing broke because the installation was side by side and the change was per task.

**Example 2: the script that fails only in the pipeline.** A build agent running Ubuntu calls a script that uses `Get-WmiObject`. It works on every developer laptop (Windows PowerShell 5.1) and fails in CI with "command not found". Installing something on the agent does not help, because the Windows management classes that `Get-WmiObject` queries do not exist on Linux at all. The fix is to put the Windows-only part behind a platform check, use `Get-CimInstance` there (it works in 5.1 and 7), and read `[System.Runtime.InteropServices.RuntimeInformation]::OSDescription` on other platforms. Starting the script with `#Requires -Version 7.0` makes an old host fail early with a clear message.

**Example 3: the unsupported runtime in the image.** Some months after release, an auditor asks which PowerShell version the container image for nightly maintenance jobs uses. The image pins an old LTS line that has reached end of support. The team adds the version to its runbook, to its image build notes and to a calendar reminder for the next LTS end date. The lesson: record the exact version, because "PowerShell" is not an answer to a support question.

**Example 4: a legacy module.** A hardware vendor's module only loads in Windows PowerShell 5.1. The team keeps one script on `powershell.exe` for that module and treats it as a candidate for replacement. Where a PowerShell 7 script must call it, they use `Import-Module -UseWindowsPowerShell` and remember that returned objects lose their methods.

## 7. Technical demonstration

The task: write a short script that tells you which PowerShell is running, and a second one that refuses to run in the wrong edition. All output below was recorded in Windows PowerShell 5.1 on the authoring machine. PowerShell 7 was not installed there, so where 7 would print something different the text says so.

Save this as `guard.ps1`:

```powershell
$v = $PSVersionTable.PSVersion
"Edition: $($PSVersionTable.PSEdition)"
"Version: $v"
"Major: $($v.Major)  Minor: $($v.Minor)"
"Is 7 or later: $($v.Major -ge 7)"
"Compare as text (wrong): $('5.1.26100.9711' -gt '10.0')"
"Compare as version (right): $([version]'5.1.26100.9711' -gt [version]'10.0')"
```

Run it with the shell you want to test. `-File` runs the script; `-NoProfile` skips your profile; `-ExecutionPolicy Bypass` is needed only if your policy blocks local scripts (Windows only; see the troubleshooting table).

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\guard.ps1
```

```text
Edition: Desktop
Version: 5.1.26100.9711
Major: 5  Minor: 1
Is 7 or later: False
Compare as text (wrong): True
Compare as version (right): False
```

Read the last two lines carefully, because they show a classic trap. Compared as **text**, `'5.1.26100.9711'` is "greater than" `'10.0'` because the text `5` sorts after the text `1`. Compared as a **version number** (`[version]`), 5.1 is, correctly, lower than 10.0. Any time you compare versions, convert both sides to `[version]` first, or compare `.Major` as a number, which is what the fourth line does and which works in both 5.1 and 7. (PowerShell 7 reports `PSVersion` as a semantic-version object that also has `PreReleaseLabel` and `BuildLabel`; `.Major` and `.Minor` are the same in both.)

Now a script that requires 7. Save as `needs7.ps1`:

```powershell
#Requires -Version 7.0
'running in PowerShell 7 or later'
```

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\needs7.ps1
```

```text
The script 'needs7.ps1' cannot be run because it contained a "#requires" statement for Windows PowerShell 7.0. The
version of Windows PowerShell that is required by the script does not match the currently running version of Windows
PowerShell 5.1.26100.9711.
    + CategoryInfo          : ResourceUnavailable: (needs7.ps1:String) [], ParentContainsErrorRecordException
    + FullyQualifiedErrorId : ScriptRequiresUnmatchedPSVersion
```

The script's body never ran: PowerShell checks `#Requires` before executing anything. Run the same file with `pwsh -File .\needs7.ps1` in PowerShell 7 and it prints `running in PowerShell 7 or later` (expected, not recorded here). `#Requires` also accepts `-PSEdition Core`, `-Modules` and `-RunAsAdministrator`.

Finally, ask both shells which one is which, from outside. This is how a deployment script can check that PowerShell 7 is installed before it relies on it:

```powershell
Get-Command pwsh -ErrorAction SilentlyContinue | Select-Object Name, Source
if (-not (Get-Command pwsh -ErrorAction SilentlyContinue)) { 'pwsh is not installed' }
```

On the authoring machine the first command returned nothing and the second printed `pwsh is not installed`, because only Windows PowerShell 5.1 was present. `-ErrorAction SilentlyContinue` turns the "not found" error into an empty result, so the `if` can test it.

## 8. Hands-on lab

**C07-LAB01: Same shell, two operating systems** (tier: local-vm, free, about 90 to 120 minutes). Full instructions: `labs/LAB01_Same_Shell_Two_Operating_Systems/README.md`.

Summary: you install PowerShell 7 on your computer and on an Ubuntu 24.04 VM (or WSL2), set up Visual Studio Code and a profile that sets a marker variable, then run the provided `Get-ShellReport.ps1` in Windows PowerShell 5.1, PowerShell 7 and, if you can, PowerShell 7 on Linux. You save each JSON report and write `choice.md`, a short note saying which edition you would use for Brewbase and why. `check.ps1` verifies the reports and the note.

Quick start (any PowerShell):

```powershell
cd labs\LAB01_Same_Shell_Two_Operating_Systems
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1     # makes the working folder
# install pwsh 7, add the profile marker, run the report in each shell (README steps 2 to 4), write choice.md
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\check.ps1     # PASS/FAIL lines; exit code 1 on failure
```

Automation level: **partial**. The scripts are PowerShell (`.ps1`), not Bash, and installing software and creating a VM are manual. The scripts ran on Windows PowerShell 5.1 during authoring. They have not been run on PowerShell 7 or on Linux.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `pwsh` is "not recognized" right after installing | The terminal was opened before the install, so PATH is stale | Open a new terminal (or sign out and in) |
| Script works on your laptop but fails on the Linux build agent with "command not found" | It uses a Windows-only or 5.1-only command (`Get-WmiObject`, `Get-EventLog`) | Use `Get-CimInstance` or `Get-WinEvent` on Windows, guard Windows-only code with a platform check, and add `#Requires -Version 7.0` so the wrong host fails early |
| `curl -o file url` fails with "A parameter cannot be found" in Windows PowerShell | In 5.1, `curl` is an alias of `Invoke-WebRequest`, not the `curl` program | Use `Invoke-WebRequest -OutFile`, or call `curl.exe` explicitly |
| Text with accents shows as garbage in another tool | The files were written with a different default encoding in 5.1 and 7 | Pass `-Encoding utf8` explicitly in scripts that exchange files |
| A task still shows an old version after "upgrading" | The task runs `powershell.exe`, which is 5.1 whatever you install | Change the task action to `pwsh -File ...`, test it |
| `running scripts is disabled on this system` | Execution policy (a Windows-only safety setting) blocks the script | `Get-ExecutionPolicy -List`; run with `-ExecutionPolicy Bypass` for lab scripts or set `CurrentUser` to `RemoteSigned`; L19 explains signing |
| Profile edits have no effect | You edited the other edition's profile or the wrong host's file | Print `$PROFILE` in the shell you use; each edition and host has its own |
| `Set-PSReadLineOption : A parameter cannot be found that matches parameter name 'PredictionSource'` | PSReadLine older than 2.1 (the in-box one in 5.1) | Guard with the `if` from section 5.5 or update PSReadLine in 5.1 with `Install-Module PSReadLine` |
| `Unable to locate package powershell` on Ubuntu | Microsoft repository not registered, or `apt-get update` skipped | Repeat section 5.3 from the `dpkg -i` line |
| Version comparison gives a wrong answer | Versions compared as text | Cast both sides to `[version]` or compare `.Major` as a number |

**Debugging the lab check.** `FAIL ... profile marker loaded marker is ''` means the report was made without your profile (you used `-NoProfile`) or the marker line is not in that edition's profile file. `FAIL ... default encoding is UTF-8 first byte E9` means the "7" report was produced by Windows PowerShell 5.1; run the report from inside `pwsh`.

## 10. Best practices

- **Name the edition in every runbook, scheduled task and script header.** `#Requires -Version 7.0` and `pwsh -File` leave no doubt.
- **Use the current LTS release for production automation** and record the exact version. Calendar its end of support.
- **Install 7 beside 5.1; migrate one script at a time** and test each one in the new shell.
- **Write full cmdlet names and explicit encodings** in scripts so they behave the same on every platform.
- **Keep profiles small and never depend on them in automation.** Run unattended jobs with `-NoProfile`.
- **Never type secrets on a command line:** the history file is plain text.
- **Use VS Code with the PowerShell extension** for anything longer than a one-liner, and keep the extension updated.
- **Treat the compatibility layer as a bridge**, not as architecture.

## 11. Knowledge check

Answers are in `exercises/L01_answers.md`.

1. **(Multiple choice)** Which statement about Windows PowerShell 5.1 is correct?
   a) It is cross-platform  b) It runs on the modern .NET  c) It ships with Windows and receives security fixes but no new features  d) It is the Core edition

2. **(Multiple choice)** You install PowerShell 7 on a Windows server. What happens to the existing `powershell.exe`?
   a) It is replaced by 7  b) It is removed  c) It stays, side by side, and keeps running Windows PowerShell 5.1  d) It becomes a shortcut to `pwsh`

3. **(Conceptual)** A colleague says "I upgraded PowerShell, so my scheduled tasks now run in 7." What is probably wrong with the statement, and how do you check?

4. **(Predict the output)** What does each line print in Windows PowerShell 5.1 build 5.1.26100.9711? Explain the last one.
   ```powershell
   $PSVersionTable.PSEdition
   $PSVersionTable.PSVersion.Major -ge 7
   [version]'5.1.26100.9711' -gt [version]'10.0'
   '5.1.26100.9711' -gt '10.0'
   ```

5. **(Scenario)** A script uses `Get-WmiObject -Class Win32_OperatingSystem` to print the operating system name. A Linux CI agent running PowerShell 7 reports "command not found". Explain why installing PowerShell 7 on the agent could not have prevented it, give the fix, and name one line that makes the failure clearer next time.

6. **(Scenario)** A vendor module only loads in Windows PowerShell 5.1, and you want to call it from a PowerShell 7 script. Describe the technique, how it works, and one limitation of what you get back.

7. **(Calculation and reasoning)** A support calendar says your LTS line ends support on 10 November 2026 and today is 16 November 2026. How many days ago did support end? What would you do in the next two weeks?

8. **(Practical)** Write the commands that create your current edition's profile only if it does not exist, and open it in VS Code. Why is the `Test-Path` guard needed?

9. **(Practical)** After editing your 7 profile you start `powershell.exe` and the change is missing. Explain why, and show how to find the right file.

## 12. Practical assignment

**Scenario.** The Brewbase platform team will use PowerShell for operations on a mixed estate: a Windows jump host and Ubuntu build agents. You are asked to prepare a working setup and a one-page decision note. Complete **C07-LAB01** and write the note.

**Requirements.**

1. PowerShell 7 (current LTS) is installed on your computer, and its exact version is recorded in `report-7.json`.
2. `report-5.1.json` (Windows PowerShell) and `report-7.json` exist and `check.ps1` accepts them: edition, version, profile marker, UTF-8 default encoding in 7.
3. If you have a Linux VM or WSL2, `report-7-linux.json` exists and shows `Platform` `Linux` and `DirectorySeparator` `/`.
4. VS Code has the PowerShell extension, and you can switch the session between 5.1 and 7.
5. `choice.md` (at least 40 words, aim for 120) names the edition and version for new Brewbase automation, the cases that still need 5.1, and the support date you checked.
6. In `choice.md`, list three differences between the reports (for example `PSEdition`, `DotNetRuntime`, `SetContentFirstByte`) and one script that would break if moved from 5.1 to 7 unchanged.
7. `check.ps1` prints PASS for every check.

Acceptance: all `check.ps1` checks pass and the note passes a read-through: a colleague can tell which shell to use on the jump host and on the build agent, and what to re-check before the next LTS end date. Hints: `exercises/L01_hints.md`. Reference solution: `exercises/L01_solution.md`.

## 13. Lesson summary

- "PowerShell" is two products. Windows PowerShell 5.1 (`powershell.exe`, Desktop edition, .NET Framework, Windows only, in-box, no new features) and PowerShell 7 (`pwsh`, Core edition, modern .NET, cross-platform, open source, regular releases).
- PowerShell 7 installs beside 5.1; each has its own profile, module folders and configuration. Installing 7 changes nothing that calls `powershell.exe`.
- 7 has LTS and stable releases with end-of-support dates; use the current LTS for production and record the exact `$PSVersionTable.PSVersion`. PowerShell 7.4 LTS support ended in November 2026.
- Differences that break scripts: platform, Windows-only commands (`Get-WmiObject`, `Get-EventLog`), the `curl`/`wget` aliases, default encoding (ANSI in 5.1, UTF-8 in 7) and newer language features.
- Install with winget or MSI on Windows, with the Microsoft apt repository on Ubuntu 24.04, with Homebrew on macOS. Open a new terminal afterwards.
- Use VS Code with the PowerShell extension, a small profile, and PSReadLine history and predictions; ISE is Windows PowerShell only and gets no new features. The 2.0 engine is gone from current Windows.
- Use `#Requires -Version 7.0` and compare versions as `[version]` or by `.Major`, never as text.

**Next:** C07-L02 explains discovery and the object pipeline: how to find any command with `Get-Command`, `Get-Help` and `Get-Member`, and why passing objects instead of text changes how you write automation.

## 14. Further learning

All optional.

- **PowerShell documentation** (Microsoft Learn): the official reference, including install instructions for each platform, the support lifecycle page and the differences between 5.1 and 7. https://learn.microsoft.com/en-us/powershell/
- **PowerShell 101** (Microsoft, Mike F. Robbins): a free online book for beginners that covers the shell, the pipeline and scripting basics. https://learn.microsoft.com/en-us/powershell/scripting/learn/ps101/00-introduction
- **Under The Wire** (community): free PowerShell wargames that train command-line skills, useful from L02 onward. https://underthewire.tech/ (availability of the service can vary).
