---
id: C07-L17
course: C07
module: C07-M6
title: Desired State Configuration
level: intermediate
type: mixed
estimated_minutes: 150
prerequisites: [C07-L14]
environment: local-vm
cost: "Free. The scripted half runs on any Windows machine; applying the web server configuration needs a Windows Server VM (evaluation edition is free)."
tools: ["Windows PowerShell 5.1 with PSDesiredStateConfiguration 1.1 (examples recorded with 5.1.26100.9711 on Windows 11, as a non-administrator)", "PowerShell 7 with PSDesiredStateConfiguration 2.x (not installed on the authoring machine; unverified)", "DSC v3 dsc command (not installed on the authoring machine; unverified)", "Windows Server 2025 evaluation VM with IIS (manual part)"]
diagrams: [C07-D07]
labs: [C07-LAB17]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Desired State Configuration

## 1. Lesson introduction

Brewbase runs its web front end on three Windows servers behind a load balancer. The first server was built by hand two years ago: someone installed IIS, created a folder, created a site on port 8080 and copied the files. The second was built from the notes of the first, minus two steps nobody wrote down. The third was built last week by a new colleague who also fixed a performance problem by switching a setting on that one server only. Now `web02` returns a 404 for a file `web01` serves happily, and nobody can say how the three servers differ, because the "documentation" is the servers themselves.

A script could rebuild each server, but a build script has a weakness: it describes *steps*, and steps only make sense from a known starting point. Run it on a server that is half built and it fails on the second step, or worse, it succeeds and creates a duplicate site. What you want is a description of the *end result* ("IIS is installed; this folder exists; this site listens on 8080") and an engine that works out the steps, leaves alone what is already right, and can tell you when a server has wandered away from the description.

That idea is **Desired State Configuration (DSC)**: you declare the state a machine should be in, and a tool makes it so, repeatedly and safely. This lesson explains the idea (declarative, idempotent, Get-Test-Set), the three generations of DSC that you will meet in 2026 (Windows PowerShell's DSC 1.1, PowerShell 7's PSDSC 2 and the new cross-platform DSC v3), how to write and apply a configuration, how to prove a second run changes nothing, and how to choose between DSC, Ansible and Azure Machine Configuration.

**The problem this lesson solves:** hand-built and script-built servers drift apart and cannot be rebuilt reliably; a declarative, idempotent configuration makes the intended state explicit, testable and repeatable.

## 2. Prerequisites

- Remoting with PowerShell and the lab VMs from [C07-L14](L14_Remoting_Over_WinRM_And_Just_Enough_Administration.md); an elevated session on a Windows Server VM for the manual part. You also need the C03 Windows Server lab (or the provided build script) for IIS.
- Functions, scripts and splatting from the earlier language lessons (the configuration syntax looks like a function with special keywords).
- Basic IIS ideas: a site is a name, a binding (port and optionally host name) and a physical folder. C03 introduced Windows Server roles and features.

**Self-check:**
1. What is the difference between a script that runs `New-Item` and one that checks `Test-Path` first?
2. What does it mean for an operation to be idempotent? Give one operation that is, and one that is not.
3. How do you start an elevated PowerShell session, and how do you tell that you are in one?

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** declarative configuration, idempotence and the Get, Test and Set model, and relate them to drift and convergence.
2. **Compare** DSC 1.1 (LCM and MOF), PSDSC 2 for PowerShell 7 and DSC v3 (the `dsc` command with JSON or YAML documents).
3. **Write and apply** a configuration that installs a role and deploys a site, and **verify** that a second run changes nothing.
4. **Choose** between DSC, Ansible and Azure Machine Configuration for a given scenario.

## 4. Conceptual explanation

### 4.1 Imperative versus declarative

An **imperative** script says *how*: "install IIS; create the folder; create the site". A **declarative** document says *what*: "IIS is present; the folder exists; a site named Brewbase listens on 8080". The first is a recipe, the second is a picture of the finished dish. Both have their place. A migration that must run once, in order, is imperative by nature. A server that must stay in a known shape is better described declaratively, because the engine can repeat the description every hour without anyone thinking about the order.

Three properties follow from the declarative style and define the vocabulary of this lesson:

- **Idempotence.** An operation is **idempotent** if running it once or ten times leaves the system in the same state. "Ensure the folder exists" is idempotent; "create the folder" is not (the second attempt fails or duplicates). Idempotence is what makes a configuration safe to run on a schedule.
- **Drift.** **Configuration drift** is the gap that opens between a machine's actual state and the intended one: a hotfix applied by hand, a package updated by an installer, a setting changed during an incident and never reverted. Drift is normal; being unable to *see* it is the problem.
- **Convergence.** **Convergence** is the process of moving the actual state to the desired state. A tool that applies a configuration repeatedly converges each machine, whatever its starting point, and a converged machine reports "no changes".

### 4.2 The Get, Test and Set model

Every DSC resource, in every generation of DSC, is implemented around three operations:

- **Get** returns the *current* state of the thing the resource manages (the registry value, the folder, the Windows feature) as properties.
- **Test** compares the current state with the *desired* properties and returns true or false. It must change nothing.
- **Set** makes the change that brings the thing to the desired state. The engine calls it only when Test returned false.

A **resource** is the unit that knows how to Get, Test and Set one kind of thing: `File`, `Registry`, `WindowsFeature`, `Service`, `User`, `Script` and many more. A **configuration** (or configuration document) is a list of resource instances with the desired properties of each. The engine (the LCM in DSC 1.1, `Invoke-DscResource` in PSDSC 2, the `dsc` executable in v3) walks the list in dependency order and, for each, runs Test, and Set only if needed. Section 5 draws the loop. Because Set runs only when Test fails, a second run of a converged configuration performs no Sets at all: that is idempotence implemented.

**The "Test is trustworthy" rule.** The engine believes Test. A badly written resource whose Test always returns false re-applies on every run (noisy, sometimes destructive); one whose Test always returns true never fixes anything. This matters most for the **Script** resource, where *you* write Get, Test and Set blocks: the lab does that for the IIS site, and you must test all three blocks.

### 4.3 DSC 1.1: Windows PowerShell, MOF files and the LCM

**DSC 1.1** is the generation built into Windows PowerShell 5.1 (and Windows Server). It is a mature feature that Microsoft maintains but has stopped developing, in line with Windows PowerShell 5.1 itself. You will still meet it constantly in existing estates. Its parts:

- **The `Configuration` keyword.** A configuration looks like a function; inside it a `Node` block lists resources with their properties. Calling the configuration like a function **compiles** it into a **MOF** file (Managed Object Format), one `<node>.mof` per node, in a folder you choose. A MOF is a plain text file with one `instance of ...` block per resource. Compiling needs no administrator rights and does not change the machine; section 7.2 shows a real one.
- **The Local Configuration Manager (LCM).** The LCM is the DSC engine that runs on every Windows machine as part of the WMI/CIM infrastructure. It holds the current MOF ("the configuration document"), applies it, and, depending on its settings, keeps checking. Its behaviour is set by a **meta-configuration** (`[DscLocalConfigurationManager()]` attribute and `Set-DscLocalConfigurationManager`). The key settings are `ConfigurationMode` (`ApplyOnly`, `ApplyAndMonitor`, which only reports drift, or `ApplyAndAutoCorrect`, which also repairs it), `ConfigurationModeFrequencyMins` (default 15), `RefreshMode` (`Push` or `Pull`) and `RebootNodeIfNeeded`.
- **Push mode.** You apply a MOF yourself with `Start-DscConfiguration -Path .\mof -Wait -Verbose` (needs an elevated session) or to a remote machine with `-CimSession`. That is the mode in this lesson. **Pull mode** has nodes fetch their configuration from a server on a schedule; it needs a pull server or a service, and Microsoft has deprecated the on-premises pull server route in favour of Azure Machine Configuration, so this course covers push only.
- **Inspecting.** `Get-DscConfiguration` shows the current state of the applied resources, `Test-DscConfiguration` returns whether the machine is in the desired state (`-Detailed` lists each resource), `Get-DscConfigurationStatus` shows the last run, and `Get-DscResource` lists the available resources.
- **Resources.** In-box resources include `File`, `Registry`, `Service`, `Environment`, `Archive`, `Group`, `User`, `Package`, `Script`, `WindowsFeature` and `WindowsProcess`. More come from modules on the PowerShell Gallery (for example for networking or IIS); many older community modules were prefixed `x` ("experimental") and some are no longer maintained, so check a module's status before you build on it.

Limits to remember: DSC 1.1 runs only on Windows PowerShell 5.1, MOF is an awkward format, errors from the LCM can be cryptic, and a few resources need reboots. Its strengths: it is in the box, well documented and has years of resources.

### 4.4 PSDSC 2: DSC resources from PowerShell 7

PowerShell 7 does not contain the 1.1 engine. Microsoft ships a **PSDesiredStateConfiguration 2.x** module on the PowerShell Gallery that lets PowerShell 7 *use* DSC resources without the LCM. In practice:

- **No LCM, no MOF compile, no `Start-DscConfiguration`.** There is no engine in the background and no meta-configuration.
- **`Invoke-DscResource`** is the interface: you name a resource and a method (`Get`, `Test` or `Set`) and pass properties as a hashtable, from any script or scheduler: `Invoke-DscResource -Name Registry -ModuleName PSDesiredStateConfiguration -Method Test -Property @{ ... }`.
- It can use resources written as PowerShell classes or in the older script-module style that work in PowerShell 7, but resources that depend on the 1.1 engine, such as the binary in-box `File` resource, may not be available (list what your session can see with `Get-DscResource`).

PSDSC 2 therefore suits "call a resource from my own script" rather than "describe a whole machine". That role is now taken by DSC v3.

*Authoring note:* neither PowerShell 7 nor PSDSC 2 were installed on the authoring machine, so the PSDSC 2 statements here come from documentation and were not run. In the DSC 1.1 section, `Invoke-DscResource` in Windows PowerShell 5.1 failed for a non-administrator with `The WMI service returned an 'access denied' error`, because in 1.1 it talks to the LCM.

### 4.5 DSC v3: the `dsc` command

**DSC v3** is a rewrite: a stand-alone, open-source, cross-platform command-line program (`dsc` / `dsc.exe`) that is not part of PowerShell and does not depend on it. Its main ideas:

- **A command, not a service.** There is no LCM or daemon. You run `dsc` from a terminal, a scheduler or a pipeline, and it exits. Running it regularly is up to you (C07-L16).
- **Configuration documents in JSON or YAML** (no MOF). A document has a `$schema` line and a `resources` list; each entry has a `name`, a `type` such as `Microsoft.Windows/Registry`, and `properties`. Entries can declare `dependsOn`, and the document can have parameters and variables.
- **Resources in any language.** A resource is a **command that follows a contract**, described by a **resource manifest** (`*.dsc.resource.json` or YAML) saying how to call its get, test and set operations and what properties it has. It can be written in Go, Rust, C#, Python or PowerShell. *Adapters* let DSC v3 run older PowerShell resources: `Microsoft.DSC/PowerShell` for PowerShell 7-style resources and `Microsoft.Windows/WindowsPowerShell` to reach DSC 1.1 resources through Windows PowerShell.
- **Commands.** `dsc config get --file doc.yaml` reads the current state, `dsc config test` compares, `dsc config set` applies, `dsc config export` captures the current state as a document, and `dsc resource list` and `dsc resource schema --resource <type>` explore resources. The same verbs work for a single resource under `dsc resource get|test|set`.

A minimal document, as used in the lab (the property names follow the Registry resource schema at the time of writing, and you should confirm them with `dsc resource schema` on your installed version because resources evolve):

```yaml
$schema: https://aka.ms/dsc/schemas/v3/bundled/config/document.json
resources:
  - name: Brewbase role marker
    type: Microsoft.Windows/Registry
    properties:
      keyPath: HKCU\Software\C07Lab
      valueName: Role
      valueData:
        String: web
```

*Authoring note:* the `dsc` command was not installed on the authoring machine, so this document and its commands were **not executed** here. The lab ships the file, and the README tells you exactly what to expect and what to check.

### 4.6 Choosing: DSC, Ansible or Azure Machine Configuration

| | DSC 1.1 | DSC v3 | Ansible | Azure Machine Configuration |
|---|---|---|---|---|
| Platforms | Windows PowerShell 5.1 (Windows) | Windows, Linux, macOS | Linux, Windows (via WinRM or SSH), network gear | Azure VMs and Arc-enabled servers, Windows and Linux |
| Model | Declarative, state on the node, LCM | Declarative, command-line, no agent of its own | Declarative-ish tasks, push from a control node, agentless | Policy-driven: assign a package; a guest agent audits (and optionally remediates) |
| Format | PowerShell + MOF | JSON / YAML | YAML playbooks | DSC-based packages and Azure Policy |
| Continuous drift correction | LCM `ApplyAndAutoCorrect` | You schedule it | You schedule it | Built in via Azure Policy |
| Where it shines | Existing Windows estates | New cross-platform config with a small tool | Mixed estates, orchestration, one tool for everything | Compliance and drift at scale in Azure |

**Azure Machine Configuration** is the Azure service that audits and configures machine settings using DSC under the hood. It is the **successor to Azure Automation State Configuration**, whose retirement Microsoft has announced; if you meet DSC pull servers or "Azure Automation DSC" in old documents, the migration target is Machine Configuration (check the current Azure retirement notice for dates). **Ansible** is owned by C14 and is often the pragmatic choice when the estate is mixed or when the team already runs it: it also manages Windows. A practical rule of thumb:

- *One Windows estate, existing DSC skills, no cloud:* DSC 1.1 with a scheduled push, or Ansible if the team prefers one tool.
- *New work that must run on Windows and Linux with a small footprint:* DSC v3.
- *Compliance and drift reporting across many Azure or Arc machines:* Azure Machine Configuration.
- *Orchestrating a sequence across many machines (deploys, rolling restarts):* Ansible or a pipeline; DSC describes a machine, not a rollout.

### Key terms

- **Declarative / imperative:** describing the end state / describing the steps.
- **Idempotent:** running the operation repeatedly gives the same result as running it once.
- **Drift:** divergence of the real state from the desired state.
- **Convergence:** bringing the real state to the desired state.
- **Resource:** a unit with Get, Test and Set operations for one kind of thing.
- **Configuration / MOF / configuration document:** the list of resource instances (PowerShell source, compiled MOF text, or JSON/YAML).
- **LCM:** Local Configuration Manager, the DSC 1.1 engine on each node.
- **Push / pull:** you send the configuration to the node / the node fetches it.

## 5. Architecture and working principles

```mermaid
%% C07-D07 Get-Test-Set convergence loop
%% Used in: C07-L17. Alt text: A loop that starts from a desired-state document. For each resource the engine runs Get to read the current state and Test to compare it with the desired state. If they match it reports compliant and does nothing; if not, it runs Set to change only what differs and tests again. Manual changes (drift) re-enter the loop on the next run or monitoring interval.
flowchart TD
    D["Desired state document<br/>(configuration / MOF / dsc YAML)"] --> R["Take next resource"]
    R --> G["Get: read the current state"]
    G --> T{"Test: current state<br/>equals desired state?"}
    T -- "yes" --> OK["Compliant: change nothing<br/>(idempotent no-op)"]
    T -- "no" --> S["Set: change only what differs"]
    S --> T2{"Test again:<br/>now equal?"}
    T2 -- "yes" --> OK2["Converged: report changed"]
    T2 -- "no" --> F["Report failure with the reason"]
    OK --> N{"More resources?"}
    OK2 --> N
    F --> N
    N -- "yes" --> R
    N -- "no" --> W["Wait for next run or monitor interval"]
    DR["Drift: someone edits the server by hand"] -.-> W
    W --> R
```

*Figure C07-D07: the Get-Test-Set convergence loop. A resource is changed only when its Test fails.*

How to read it:

1. The engine starts from a **desired state document**: a MOF compiled from a configuration (DSC 1.1), a hashtable passed to `Invoke-DscResource` (PSDSC 2) or a YAML/JSON document (DSC v3).
2. It takes the next resource in **dependency order** (`DependsOn` makes the page wait for its folder).
3. **Get** reads the current state; **Test** compares it with the desired properties.
4. If they are equal, the resource is **compliant** and nothing is changed. This branch is what makes a second run a no-op.
5. If not, **Set** changes only what differs, and the engine tests again. A failure is reported with its reason; the engine goes on to independent resources (a resource that depends on a failed one is skipped).
6. After the last resource the engine **waits**: for the next scheduled push, the LCM's next monitor interval, or the next time you run `dsc`. **Drift** (a hand edit) shows up in the next pass as a failed Test, and is repaired (`ApplyAndAutoCorrect`, a scheduled `dsc config set`) or only reported (`ApplyAndMonitor`, `dsc config test`).

*Alt text: a loop from a desired-state document through Get and Test; compliant resources are left alone, differing ones are changed by Set and tested again; drift re-enters the loop on the next pass.*

What the DSC 1.1 engine does when you run `Start-DscConfiguration -Path .\mof -Wait -Verbose` on the server:

1. The cmdlet sends the MOF to the LCM through CIM (WMI). It needs an elevated session because the LCM runs as `SYSTEM` and changes the machine.
2. The LCM stores it as `pending.mof`, then reads the dependency order.
3. For each resource it loads the provider (for example the `Registry` PowerShell module, or the native `File` provider) and calls Test then Set as needed; `-Verbose` prints each call.
4. On success the LCM moves the document to `current.mof` and records the run, readable with `Get-DscConfigurationStatus`.
5. With `ConfigurationMode = ApplyAndAutoCorrect` the LCM repeats the cycle every `ConfigurationModeFrequencyMins`; with the default `ApplyAndMonitor` it reports drift but does not fix it.

## 6. Real-world engineering examples

Illustrative scenarios.

- **The fourth web server.** A team added a fourth web node and, instead of copying notes, applied the same configuration. Ten minutes later the server was serving the site. The configuration had one parameter (`-Port`), the only thing that differed from staging.
- **Drift found by `Test-DscConfiguration`.** A weekly report listed servers where `Test-DscConfiguration -Detailed` returned false. The first week showed 11 of 60; most were a log-level setting changed during an incident and never reverted. The team decided whether each change should become part of the configuration or be reverted. Seeing drift turned folklore into a to-do list.
- **The resource whose Test always said false.** A `Script` resource ran a Get/Test/Set for a scheduled task, but its Test compared the task's *last run time* with a fixed value. It re-applied every 15 minutes and restarted the task each time. The fix was to compare only the properties that define the desired state (the trigger and the action).
- **Auto-correct that fought an installer.** With `ApplyAndAutoCorrect` the LCM kept reverting a registry setting that a vendor agent changed on every start. The two tools flipped the value forever. The team switched that node to monitor mode and raised the conflict with the vendor.
- **Choosing the cloud-native option.** A company with 800 Azure and Arc servers needed an audit of "is the TLS setting right" with automatic remediation for some settings. Running push scripts on 800 machines was unattractive, so they used Azure Machine Configuration policies, which report compliance centrally.
- **Mixed estate, one tool.** A shop with Linux and Windows hosts chose Ansible for everything because the operations team already knew it; DSC was kept only for a few legacy Windows servers that already had MOFs.

## 7. Technical demonstration

Everything below marked "ran" was executed on Windows 11 with Windows PowerShell 5.1.26100.9711 as a standard user. Applying a configuration with the LCM needs an elevated session on a server, so section 7.4 is the *expected* result and was **not** run here. The machine name is replaced by `BREW-LAP01` and user paths are shortened.

### 7.1 Writing a configuration

The lab file `BrewbaseWeb.ps1` declares the web server. It is a function-like block with parameters, one node and four resources:

```powershell
Configuration BrewbaseWeb {
    param([string]$SiteRoot = 'C:\inetpub\brewbase', [int]$Port = 8080)
    Import-DscResource -ModuleName PSDesiredStateConfiguration
    Node 'localhost' {
        WindowsFeature IIS      { Name = 'Web-Server'; Ensure = 'Present' }
        File SiteFolder         { DestinationPath = $SiteRoot; Type = 'Directory'; Ensure = 'Present' }
        File IndexPage          { DestinationPath = (Join-Path $SiteRoot 'index.html'); Contents = '<h1>Brewbase</h1>'
                                  Ensure = 'Present'; DependsOn = '[File]SiteFolder' }
        Script BrewbaseSite     { DependsOn = '[WindowsFeature]IIS', '[File]SiteFolder'
                                  GetScript = { ... }; TestScript = { ... }; SetScript = { ... } }   # see the lab file
    }
}
```

Each line has the form `ResourceType InstanceName { properties }`. `Ensure = 'Present'` is the declarative core: it says what must be true, not what to run. `DependsOn` expresses ordering as `'[Type]Name'`. The `Script` resource carries your own Get, Test and Set blocks; `$using:Port` passes a configuration parameter into them.

### 7.2 Compiling to a MOF (ran, for a smaller configuration)

Compiling is calling the configuration like a function. Run with a smaller configuration of two `File` resources and a `Registry` resource (same syntax; this one is safe to compile anywhere):

```text
> $r = BrewbaseWeb -OutputPath $env:TEMP\c07-dsc\mof
> $r.FullName
C:\Users\...\Temp\c07-dsc\mof\localhost.mof
> Get-ChildItem $env:TEMP\c07-dsc\mof | Select-Object Name, Length
Name          Length
----          ------
localhost.mof   4536
```

The first lines of the MOF, one `instance of` block per resource (paths and generator details shortened):

```text
instance of MSFT_FileDirectoryConfiguration as $MSFT_FileDirectoryConfiguration2ref
{
ResourceID = "[File]IndexPage";
 Ensure = "Present";
 Contents = "<h1>Brewbase</h1>";
 DestinationPath = "C:\\...\\c07-dsc\\site\\index.html";
 ModuleName = "PSDesiredStateConfiguration";
DependsOn = {
    "[File]SiteFolder"};
 ConfigurationName = "BrewbaseWeb";
};
instance of MSFT_RegistryResource as $MSFT_RegistryResource1ref
{
ResourceID = "[Registry]Marker";
 ValueName = "Role";
 Key = "HKEY_CURRENT_USER\\Software\\C07Lab";
 Ensure = "Present";
 ValueType = "String";
 ValueData = { "web" };
 ConfigurationName = "BrewbaseWeb";
};
```

Notice that the MOF contains no commands, only data: the same declarations, sorted by resource, with the dependency preserved. The MOF is the artefact you review, store in Git and ship to servers. The lab's `check.ps1` compiles the real IIS configuration (WindowsFeature, File, File, Script) and verifies the resource IDs and the `DependsOn` link. The compiled text of that fuller MOF was checked by the lab script, not pasted here.

The resources available in Windows PowerShell 5.1 (ran `Get-DscResource -Module PSDesiredStateConfiguration`; version column omitted for brevity):

```text
Name                      ImplementedAs
----                      -------------
File                             Binary
Archive                      PowerShell
Environment                  PowerShell
Group                        PowerShell
Log                              Binary
Package                      PowerShell
Registry                     PowerShell
Script                       PowerShell
Service                      PowerShell
User                         PowerShell
WindowsFeature               PowerShell
WindowsProcess               PowerShell
... plus Composite resources such as ServiceSet and WaitForAll
```

### 7.3 The Get, Test and Set loop, run for real (ran)

Applying with the LCM needs administrator rights, but the resource implementations are ordinary PowerShell modules. The in-box `Registry` resource lives in `...\PSDesiredStateConfiguration\DSCResources\MSFT_RegistryResource\MSFT_RegistryResource.psm1` and exports `Get-TargetResource`, `Test-TargetResource` and `Set-TargetResource`: exactly the model of section 4.2. The lab's `Invoke-ConvergenceDemo.ps1` imports that module and drives it by hand for one value under `HKCU` (no administrator needed):

```powershell
$p = @{ Key = 'HKEY_CURRENT_USER\Software\C07Lab'; ValueName = 'Role'; ValueData = 'web'; ValueType = 'String'; Ensure = 'Present' }
Test-RegTargetResource @p        # False: nothing exists yet
Set-RegTargetResource  @p        # create it
Test-RegTargetResource @p        # True
Test-RegTargetResource @p        # True again: nothing to do
Set-ItemProperty HKCU:\Software\C07Lab -Name Role -Value 'db'    # someone edits it by hand
Test-RegTargetResource @p        # False: drift detected
Set-RegTargetResource  @p        # converge again
Test-RegTargetResource @p        # True
```

Recorded output:

```text
1 start (nothing exists)     Test = False
2 after first Set            Test = True
3 second Test, no change     Test = True
4 after manual drift         Test = False
5 after reapply              Test = True
```

Line 3 is the idempotence proof: after convergence Test is true, so an engine would call no Set. Line 4 is drift made visible, and line 5 is convergence. This is what the LCM does for every resource on every pass, only automatically.

### 7.4 Applying and verifying with the LCM (expected; not run here)

On the Windows Server VM, in an elevated Windows PowerShell 5.1 session:

```powershell
. .\BrewbaseWeb.ps1
BrewbaseWeb -OutputPath .\mof
Start-DscConfiguration -Path .\mof -Wait -Verbose -Force
Test-DscConfiguration -Detailed
```

Expected on the first run: verbose lines such as `Perform operation 'Invoke CimMethod' with following parameters ...`, `[[WindowsFeature]IIS] ... Set` for the features that were missing, and a finished message; `Test-DscConfiguration` then returns `True`. Check the site with `Invoke-WebRequest http://localhost:8080` (status 200, content `<h1>Brewbase</h1>`). To prove convergence, run `Start-DscConfiguration` again: the verbose output shows each `Test` returning `True` (`... in desired state`) and **no** `Set` lines. Then introduce drift (`Remove-Item C:\inetpub\brewbase\index.html`), run `Test-DscConfiguration` (expect `False`; `-Detailed` lists `ResourcesNotInDesiredState`) and reapply (the page returns).

On the authoring machine the same cmdlets, as a non-administrator, failed as follows, which is a useful error to recognise:

```text
> Get-DscLocalConfigurationManager
Access denied
> Invoke-DscResource -Name Registry -ModuleName PSDesiredStateConfiguration -Method Test -Property @{...}
The WS-Management service cannot process the request. The WMI service returned an 'access denied' error.
```

### 7.5 The same idea as a DSC v3 document (not run)

With the `dsc` command installed (download from the project's GitHub releases or install with your package manager, and record the version with `dsc --version`), the equivalent of the loop is:

```text
dsc config test --file brewbase-web.dsc.config.yaml    # reports inDesiredState true or false per resource
dsc config set  --file brewbase-web.dsc.config.yaml    # applies; a second run reports no changes
dsc config get  --file brewbase-web.dsc.config.yaml    # current state of each resource
```

Output is JSON by default (add `--output-format yaml` or pipe through `ConvertFrom-Json`). The lab README lists what to check: `hadErrors` is false, each result's `inDesiredState` is true after `set`, and a deliberate manual change to the registry value flips `test` to false. These expectations come from the DSC v3 documentation and were not executed here.

## 8. Hands-on lab

The full lab is in [`../labs/LAB17_Declare_The_Brewbase_Web_Server/README.md`](../labs/LAB17_Declare_The_Brewbase_Web_Server/README.md). Summary:

- **Starting state:** `setup.ps1` copies the configuration `BrewbaseWeb.ps1`, a DSC v3 document and `Invoke-ConvergenceDemo.ps1` to a lab folder.
- **Your task:** (1) compile the configuration to a MOF and read it; (2) run the convergence demo and explain each line; (3) on a Windows Server VM, apply it with `Start-DscConfiguration`, introduce drift by hand, test, reapply, and show a second run changes nothing; (4) repeat the simplified version with the `dsc` command.
- **Validation:** `check.ps1` verifies the MOF contents and the convergence sequence (False, True, True, False, True); on the VM you validate with `Test-DscConfiguration` (expect `True`) and `dsc config test`.
- **Cleanup:** `cleanup.ps1` removes the lab folder and the demo registry key; on the VM remove the site and the folder and, if you wish, the Web-Server feature.
- **Automation level:** `partial` (the IIS apply and DSC v3 parts are manual and were not run here).

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `Start-DscConfiguration : Access is denied` or `Access denied` from the LCM cmdlets | Not elevated | Run Windows PowerShell as administrator on the target |
| `Cannot find module` / `Could not find the module ... for Import-DscResource` | Resource module not installed on the machine that *compiles* | Install the module (`Install-Module`) on the authoring machine and on every node |
| Configuration compiles but nothing changes | You compiled but did not apply, or applied to the wrong node | `Start-DscConfiguration -Path <mof folder>`; check `Get-DscConfigurationStatus` |
| Every run reports changes | A Test that never returns true (a `Script` resource, or a property that the system normalises, such as path case or a trailing backslash) | Run `Test-DscConfiguration -Detailed`; fix the Test or the property |
| `A second LCM operation is already in progress` | Another configuration run is active | Wait, or stop the running process; avoid two pushes at once |
| `Invoke-DscResource` fails in PowerShell 7 for `File` | The resource needs the 1.1 engine | Use a PowerShell 7-compatible resource, run through the Windows PowerShell adapter in DSC v3, or use `Copy-Item` in a script |
| A property appears ignored | Typo or a property meant for another `Ensure` value | Read `Get-DscResource -Name File -Syntax` for the allowed properties |
| The reboot flag never clears | A resource needs a reboot and `RebootNodeIfNeeded` is false | Reboot manually, or set it in the LCM meta-configuration |
| `dsc` document rejected | Wrong `$schema` URL or resource type name | `dsc resource list` for exact type names and `dsc resource schema --resource <type>` for properties |
| MOF contains a password in clear text | Compiled a credential without encryption | Never. Use a certificate-encrypted MOF or avoid credentials in the configuration (C07-L11) |

## 10. Best practices

- **Describe state, not steps**, and keep every resource idempotent. If you must write a `Script` resource, test Get, Test and Set separately.
- **Store configurations in Git**, review them like code, and treat the compiled MOF or the YAML as a build artefact.
- **Parameterise what differs** between environments (`-Port`, `-SiteRoot`) and keep one configuration for all of them.
- **Use monitor mode first.** Start with `ApplyAndMonitor` or `dsc config test` to find drift, decide what is legitimate, and only then correct automatically.
- **Make Test cheap and read-only.** Test must never change anything.
- **Never put secrets in a configuration**: a plaintext password in a MOF is a leak. Use certificates, a secret store or managed identities.
- **Prove convergence.** After every apply, run it a second time and require "no changes"; add that to the pipeline.
- **Pick the tool for the estate**, not the novelty: DSC 1.1 where it already works, DSC v3 for new cross-platform work, Machine Configuration for Azure-scale compliance, Ansible for mixed estates.

## 11. Knowledge check

1. **(Multiple choice)** Which operation must never change the system? a) Get b) Test c) Set d) Get and Test
2. **(Conceptual)** Explain, with an example from a web server, the difference between configuring by script and configuring declaratively. Why is idempotence essential for a configuration that is applied every 15 minutes?
3. **(Output interpretation)** A test sequence prints `Test = False`, `Test = True`, `Test = True`, `Test = False`, `Test = True`. Say what happened between lines 3 and 4 and what the engine does next.
4. **(Scenario)** `Start-DscConfiguration` on a server returns `Access denied`, while `BrewbaseWeb -OutputPath .\mof` on the same machine, in the same window, worked. Why the difference?
5. **(Comparison)** Name three differences between DSC 1.1 and DSC v3, covering the engine, the document format and the platforms.
6. **(Scenario)** The LCM is set to `ApplyAndAutoCorrect`. A vendor agent sets a registry value every time it starts, and DSC sets it back every 15 minutes. What is happening, and what are two ways to resolve it?
7. **(Practical)** Write the configuration fragment for a `File` resource that ensures `C:\inetpub\brewbase\health.txt` contains the text `ok`, and which runs only after a `File` resource named `SiteFolder`.
8. **(Decision)** Choose DSC 1.1, DSC v3, Azure Machine Configuration or Ansible for each: (a) 500 Arc-enabled servers must report whether TLS 1.0 is disabled; (b) one new Linux and Windows build that a developer runs from a pipeline; (c) three legacy Windows Server 2016 hosts that already have MOF files.

Answers with explanations: [`../exercises/L17_answers.md`](../exercises/L17_answers.md)

## 12. Practical assignment

**Declare the Brewbase ops share.** Write a DSC 1.1 configuration `BrewbaseOps` for a Windows file server that ensures: (1) the folder given by the parameter `-Root` (default `C:\BrewOps`) with sub-folders `logs` and `reports`; (2) a file `README.txt` in the root containing `Brewbase operations share`; (3) an environment variable `BREWOPS_ROOT` with the root path, using the `Environment` resource (it has no scope property; it sets the system-wide variable); (4) a `Registry` marker value `HKLM:\SOFTWARE\Brewbase\Role = fileserver`. Then prove idempotence and detect drift.

**Acceptance criteria:**

- The configuration compiles without errors on Windows PowerShell 5.1 to `.\mof\localhost.mof`, and the MOF contains all five resources with correct `DependsOn` (sub-folders and README after the root).
- On a test VM (elevated), `Start-DscConfiguration -Wait -Verbose` succeeds; `Test-DscConfiguration` returns `True`.
- A second `Start-DscConfiguration` makes no changes (every resource logs "in desired state"; no Set lines). Include the verbose output.
- After you delete `README.txt` by hand, `Test-DscConfiguration -Detailed` lists it under `ResourcesNotInDesiredState`; reapplying restores it.
- A short note (5 lines) says which of DSC 1.1, DSC v3, Machine Configuration and Ansible you would use if this share had to exist on 200 servers in Azure and Linux boxes too, and why.

Hints (open only after a real attempt): [`../exercises/L17_hints.md`](../exercises/L17_hints.md) · Reference solution (open last): [`../exercises/L17_solution.md`](../exercises/L17_solution.md)

## 13. Lesson summary

- **Declarative** configuration states the end result; **idempotent** operations make repeated application safe; **drift** is the gap between real and desired state; **convergence** closes it.
- Every DSC resource implements **Get, Test and Set**; the engine calls Set only when Test is false, so a converged second run changes nothing.
- **DSC 1.1** (Windows PowerShell 5.1): `Configuration` compiles to a **MOF**; the **LCM** applies it (push with `Start-DscConfiguration`, check with `Test-DscConfiguration`); elevated session required.
- **PSDSC 2** (PowerShell 7): no LCM, no MOF; `Invoke-DscResource` calls resources directly.
- **DSC v3**: the cross-platform `dsc` command, JSON or YAML documents, resources in any language; you schedule it yourself.
- **Azure Machine Configuration** replaces Azure Automation State Configuration for compliance at scale; **Ansible** (C14) is often the pragmatic tool for mixed estates and orchestration.
- Keep configurations in Git, parameterise differences, never embed secrets, start in monitor mode and always prove "second run, no changes".

## 14. Further learning

Optional. This lesson is complete without these.

- [PowerShell documentation](https://learn.microsoft.com/en-us/powershell/) (Microsoft): the DSC section covers DSC 1.1, `Invoke-DscResource` and the DSC v3 documentation.
- [Windows Server documentation](https://learn.microsoft.com/en-us/windows-server/) (Microsoft): IIS and server role background for the web server in this lesson.
- [Microsoft Azure documentation](https://learn.microsoft.com/en-us/azure/) (Microsoft): the Azure Machine Configuration overview and the Automation State Configuration retirement guidance.
