---
id: C07-L18
course: C07
module: C07-M6
title: Automating Azure with the Az module
level: intermediate
type: hands-on
estimated_minutes: 180
prerequisites: [C07-L11]
environment: cloud-free
cost: "Under USD 0.10 if the resource group is deleted the same day; a standard storage account left running costs a few cents per GB-month. The offline part of the lab is free and needs no account."
tools: ["Az PowerShell module (current release; record Get-InstalledPSResource Az and the version of Az.Accounts)", "Microsoft.PowerShell.PSResourceGet", "PowerShell 7 current LTS or Windows PowerShell 5.1 (the offline checks were run on 5.1.26100.9711; the Az cmdlets themselves were not run)", "An Azure free account or student credits (manual part)"]
diagrams: [C07-D08]
labs: [C07-LAB18]
deprecations: [DEP-64, DEP-18]
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Automating Azure with the Az module

## 1. Lesson introduction

You inherit a repository with a file called `provision-lab.ps1`. It was written in 2018 for the training team: it logs in, selects a subscription, creates a resource group and a storage account. Today it fails on the first line with `The term 'Login-AzureRmAccount' is not recognized`. If you fix that, it fails on `New-AzureRmStorageAccount`. If you fix that, a colleague who runs it twice gets an error about the resource group existing, the subscription ID in the file belongs to a subscription that was closed in 2021, and three months later finance asks why resources named `brewbase-lab-*` have been costing money since March, because nothing was tagged and nobody deleted them.

That one small script contains the whole agenda of this lesson: **the tooling changed** (AzureRM was retired and replaced by the Az module; Azure AD became Microsoft Entra ID), **sign-in changed** (interactive sign-in now carries multi-factor authentication, and automation should use identities without secrets), **scripts must be idempotent**, and **cloud resources cost money, so every script needs a cost and cleanup story**.

In this lesson you install the Az module the modern way, sign in four different ways and know which to choose, create and delete resources with Az cmdlets, write them so a second run changes nothing, migrate an AzureRM script, and finish by deleting everything and *proving* that nothing billable remains.

**The problem this lesson solves:** old Azure automation breaks, hard-codes identities and leaves resources behind; the Az module with a deliberate sign-in method, idempotent patterns, tags and a verified cleanup makes cloud automation repeatable and cheap.

## 2. Prerequisites

- Credentials and secrets from [C07-L11](L11_Credentials_And_Secrets.md): why a script must not contain a password, how a vault supplies a secret at run time, and how to choose a secret source for interactive, scheduled and CI scenarios.
- Advanced functions with `-WhatIf` (`SupportsShouldProcess`) from the earlier lessons, and `-ErrorAction` handling.
- A mental model of Azure: an **account** can own **subscriptions** (billing containers), a subscription contains **resource groups** (folders that share a lifecycle) and resources. C18 teaches Azure services in depth; here you only need those four words.
- For the manual part: an Azure free account or student credits. **Never** use a company or production subscription for this lab.

**Self-check:**
1. What does `-WhatIf` promise, and what has to be true of a cmdlet for it to work?
2. Where should a script read a secret from at run time, if not from its own text?
3. What is the difference between an Azure subscription and a resource group?

## 3. Learning objectives

After this lesson you will be able to:

1. **Install** the Az module with PSResourceGet and **authenticate** interactively, with a device code and with a service principal or federated identity.
2. **Create, tag, query and delete** Azure resources idempotently with Az cmdlets.
3. **Migrate** a legacy AzureRM script to Az and explain what changed.
4. **Clean up** all resources and verify that nothing billable remains.

## 4. Conceptual explanation

### 4.1 What changed: AzureRM, Az, Azure AD and Entra ID

Older tutorials will mislead you in four ways, so learn the corrections first.

- **AzureRM is retired.** The AzureRM PowerShell module (cmdlets such as `Login-AzureRmAccount`, `New-AzureRmResourceGroup`) was retired on 29 February 2024 (DEP-64). It no longer receives fixes and Microsoft does not support it. The replacement is the **Az module**: `Connect-AzAccount`, `New-AzResourceGroup`. Almost every AzureRM cmdlet has an Az twin with `AzureRm` replaced by `Az`, but not all parameters carried over (section 4.7). Az also targets PowerShell 7 and Windows PowerShell 5.1, while AzureRM only ran on Windows PowerShell.
- **Azure AD is Microsoft Entra ID.** The identity service formerly called Azure Active Directory was renamed Microsoft Entra ID in 2023 (DEP-18). It is the same product with a new name, so old documents saying "Azure AD" are still about this service, but the PowerShell modules changed too: the **AzureAD** and **MSOnline** modules were retired in 2025 and the replacement for managing users, groups and applications is **Microsoft Graph PowerShell** (`Connect-MgGraph`, cmdlets with the `Mg` prefix) or Microsoft Entra PowerShell. The Az module manages *Azure resources*; Graph manages *the directory*. They are separate modules with separate sign-ins.
- **Sign-in is no longer just a password.** Microsoft enforces multi-factor authentication for interactive sign-in to Azure management, including PowerShell. That is good, but it means a script that sits waiting for someone to type a password cannot run unattended. Unattended code needs a *workload identity* (a managed identity, a service principal or a federated identity, section 4.3).
- **Module size matters.** `Az` is a **roll-up** package of dozens of sub-modules (`Az.Accounts`, `Az.Resources`, `Az.Storage`, `Az.Compute`, ...). Installing everything takes minutes and hundreds of megabytes, and `Import-Module Az` loads them all. In scripts and pipelines install and import only what you use.

### 4.2 Installing the Az module with PSResourceGet

**PSResourceGet** (`Microsoft.PowerShell.PSResourceGet`) is the current package manager for PowerShell modules and scripts. It replaced PowerShellGet v2 (`Install-Module`), which still works but is no longer developed. Its cmdlets: `Find-PSResource`, `Install-PSResource`, `Get-InstalledPSResource`, `Update-PSResource`, `Uninstall-PSResource`. It is included with PowerShell 7.4 and later; on Windows PowerShell 5.1 you install the module once. C07-L12 covers repositories and trust.

```powershell
Install-PSResource -Name Az.Accounts, Az.Resources, Az.Storage -Scope CurrentUser -TrustRepository
Get-InstalledPSResource Az.* | Select-Object Name, Version
```

`-Scope CurrentUser` avoids needing administrator rights; `-TrustRepository` answers the "untrusted repository" prompt (do it only for the PowerShell Gallery you know). Installing the three sub-modules is enough for this lesson; installing `Az` itself gives you all of them. If an old `AzureRM` is installed on the same machine, uninstall it first: AzureRM and Az cannot be loaded together, and Az will refuse or conflict.

### 4.3 Signing in: Connect-AzAccount and its modes

`Connect-AzAccount` creates a **context**: who you are (an account), the **tenant** (the directory, a GUID) and the default **subscription**. Figure C07-D08 summarises which mode to choose.

- **Interactive.** `Connect-AzAccount`. A browser (or, on Windows, a system sign-in prompt) asks you to sign in, including MFA. Use it at your keyboard.
- **Device code.** `Connect-AzAccount -UseDeviceAuthentication`. The command prints a short code and a URL; you sign in on any other device. Use it over SSH, in a container or on a server without a browser.
- **Managed identity.** `Connect-AzAccount -Identity`. When your code runs *inside Azure* (a VM, a Function, an Automation account), Azure itself gives the resource an identity and the Az module fetches a token from a local endpoint. **There is no secret to store, rotate or leak.** This is the best choice whenever it applies. Grant the identity only the roles it needs (RBAC) on only the scope it needs.
- **Service principal.** An app registration in Entra ID that represents software. You sign in with `Connect-AzAccount -ServicePrincipal -Tenant <tenant-id> -ApplicationId <app-id> -CertificateThumbprint <thumbprint>` (preferred) or `-Credential` (the application ID as the user name and a client secret as the password). A secret is a password with a long expiry; keep it in a vault, read it at run time (C07-L11), rotate it, and give it a short life.
- **Workload identity federation (concept).** Instead of a stored secret, you configure the app registration to *trust tokens* from an external identity provider, for example a GitHub Actions workflow identified by repository and branch. The pipeline obtains a short-lived OIDC token and exchanges it: `Connect-AzAccount -ServicePrincipal -Tenant ... -ApplicationId ... -FederatedToken $token`. Nothing long-lived exists to steal. Pipelines and OIDC are taught in C11; for this lesson, know that it is the modern answer for CI.

**Rule of thumb:** a person uses interactive or device code; code in Azure uses a managed identity; CI uses federation; everything else uses a service principal with a certificate, and a secret only as a last resort.

*Why sign-in lives outside your script.* Our reference script never calls `Connect-AzAccount`. It checks `Get-AzContext` and stops with a clear message if nobody has signed in. The caller decides *how* to authenticate (a person, a pipeline, a managed identity), so the same script runs everywhere and no credential handling is baked into it.

### 4.4 Contexts, subscriptions and tenants

The Az module remembers where you are in a **context**. Useful commands: `Get-AzContext` (current context), `Get-AzSubscription` (subscriptions you can see), `Set-AzContext -SubscriptionId <id>` (switch), and `Get-AzTenant`. Two cautions:

- **A script must set its context explicitly.** A script that creates resources in "whatever subscription I was last in" will one day create them in production. Pass the subscription ID as a parameter and call `Set-AzContext` (our reference script does).
- **Context autosave.** By default recent Az versions save the context (tokens included) to your profile folder so the next session starts signed in. On shared machines and in CI use `Disable-AzContextAutosave -Scope Process` so nothing persists, and `Clear-AzContext` / `Disconnect-AzAccount` at the end.

### 4.5 Creating, tagging, querying and deleting resources

The core cmdlets follow the verb-noun pattern you know:

| Task | Cmdlet | Notes |
|---|---|---|
| List or fetch resource groups | `Get-AzResourceGroup [-Name n]` | With a name that does not exist, it writes an error ("does not exist"); use `-ErrorAction SilentlyContinue` to get `$null` |
| Create a group | `New-AzResourceGroup -Name n -Location westeurope -Tag @{...}` | `-Tag` takes a hashtable |
| Create a storage account | `New-AzStorageAccount -ResourceGroupName g -Name n -Location l -SkuName Standard_LRS -Kind StorageV2 -Tag @{...}` | Name: 3 to 24 characters, lowercase letters and digits, **globally unique** across all of Azure |
| Fetch a storage account | `Get-AzStorageAccount -ResourceGroupName g -Name n` | Error if missing, like the group |
| List what is in a group | `Get-AzResource -ResourceGroupName g` | The proof query for cleanup |
| Merge tags later | `Update-AzTag -ResourceId <id> -Tag @{...} -Operation Merge` | `Merge`, `Replace` or `Delete` |
| Delete a group | `Remove-AzResourceGroup -Name g -Force [-AsJob]` | Deletes everything inside, irreversibly |

**Tags** are name-value labels on groups and resources. A disciplined set is `app`, `env`, `owner` and, for temporary resources, `delete-by` (a date). Tags are how cost reports are split by team and how a clean-up script finds forgotten resources: our practical assignment is exactly that script.

**`-AsJob`.** Long operations (deleting a group with many resources, creating a VM) can take minutes. Az cmdlets that support `-AsJob` return a job object right away, and you collect the result with `Wait-Job` and `Receive-Job`, exactly as in C07-L16. Use it to start several slow operations in parallel.

**Location and cost.** Prices and availability depend on the region. The lab's `Standard_LRS` StorageV2 account with no data costs almost nothing, but "almost" times a forgotten month times a hundred colleagues is not nothing, which is why the lab ends with deletion.

### 4.6 Idempotent patterns and `-WhatIf`

Remember idempotence from the previous lesson: running a script twice must leave the same state, and the second run must not fail. Az cmdlets do not give you that for free. Whether `New-AzStorageAccount` on an existing name fails, updates or prompts depends on the cmdlet and parameters, so we use the pattern **get, then create if missing**:

```powershell
$rg = Get-AzResourceGroup -Name $name -ErrorAction SilentlyContinue
if (-not $rg) { $rg = New-AzResourceGroup -Name $name -Location $loc -Tag $tags }
```

Three details make it robust. The name must be **deterministic** (the same inputs produce the same storage account name, as our script does by hashing the subscription ID), otherwise each run invents a new account. `-ErrorAction SilentlyContinue` on the *Get* converts "not found" into `$null`, but never use it on the create. And **wrap each change in `ShouldProcess`** so `-WhatIf` shows the plan without creating anything: Az's own `New-*`/`Remove-*` cmdlets support `-WhatIf` too, but your script's *decisions* (do I need to create it?) are most readable when guarded explicitly.

### 4.7 Migrating an AzureRM script

Migration has three levels, from quickest to best:

1. **Aliases (stopgap).** `Enable-AzureRmAlias` (in `Az.Accounts`) lets old `*-AzureRm*` cmdlet names resolve to the Az cmdlets in the current session. The script runs, but you have only hidden the problem. Use it to get unblocked, not to finish.
2. **Mechanical conversion.** The **Az.Tools.Migration** module scans scripts and produces an upgrade plan: `Find-AzUpgradeCommandReference -FilePath script.ps1` shows which commands need changing, `New-AzUpgradeModulePlan -FromAzureRmVersion 6.13.1 -ToAzVersion latest -DirectoryPath .\scripts` writes a plan, and `Invoke-AzUpgradeModulePlan -Plan $plan -FileEditMode SaveChangesToNewFiles` produces converted copies (use `ModifyExistingFiles` only on a clean Git working tree so you can review the diff).
3. **Manual review.** Fix what a tool cannot: hard-coded identities, interactive login lines, parameter renames, idempotence and tags.

Common mappings:

| AzureRM | Az | Note |
|---|---|---|
| `Login-AzureRmAccount` / `Add-AzureRmAccount` | `Connect-AzAccount` | Choose the mode deliberately (4.3) |
| `Select-AzureRmSubscription` | `Set-AzContext` or `Select-AzSubscription` | Set the subscription from a parameter |
| `Get-/New-/Remove-AzureRmResourceGroup` | `Get-/New-/Remove-AzResourceGroup` | Same parameters; `-Tag` (alias `-Tags` in some cmdlets) |
| `New-AzureRmStorageAccount ... -Type` | `New-AzStorageAccount ... -SkuName` | `-Type` was replaced by `-SkuName` |
| `AzureRM.Profile`, `AzureRM.Resources` | `Az.Accounts`, `Az.Resources` | Module names change too |

*Authoring note:* these mappings come from the Az documentation and Microsoft's migration guide; the Az cmdlets themselves were not available to run on the authoring machine. The lab's offline checks verify that *your* migrated script no longer calls any `AzureRm` cmdlet and uses `-SkuName` rather than `-Type`.

### 4.8 Az PowerShell, Azure CLI or Bicep?

Three tools overlap; pick by the job:

- **Az PowerShell**: object output you pipe into `Where-Object` and `Export-Csv`, which is excellent for queries, reports, glue and operations tasks. It fits when the rest of your automation is PowerShell.
- **Azure CLI (`az`)**: terse commands, JSON by default, runs from Bash or PowerShell, and is the most common tool in tutorials and pipelines for Linux-centric teams.
- **Bicep** (and Terraform): a *declarative* description of infrastructure that Azure compares with reality and applies, with previews (`what-if`) and no hand-written get-then-create logic. It is the right tool for long-lived infrastructure, and it is owned by C13 (infrastructure as code). Azure services themselves are owned by C18.

A useful split: **declare** durable infrastructure with Bicep or Terraform; **operate** it, query it and automate day-to-day tasks with Az PowerShell or the CLI. This lesson uses scripts because they teach the building blocks (sign-in, contexts, idempotence, cleanup) that every tool relies on.

### 4.9 Cost: boxes, budgets and cleanup

A cloud lab has a cost box: a statement of what it can cost and how you will stop it. Ours is: one resource group, one empty storage account, same-day deletion, under USD 0.10. Three controls:

- **Tags with an owner and a `delete-by` date** make forgotten resources visible and scriptable.
- **A budget with alerts** (for example 5 USD with alerts at 80 percent of actual spend). In PowerShell: `New-AzConsumptionBudget` (module `Az.Billing`) or create it in the portal. A budget **notifies; it does not stop spending**, so it is a smoke alarm, not a sprinkler.
- **Verified cleanup**: delete the resource group, then prove it: `Get-AzResource -ResourceGroupName <name>` returns nothing and `Get-AzResourceGroup -Name <name>` reports it does not exist. Billing data lags by hours, so also check the portal's cost analysis the next day.

### Key terms

- **Az module:** the PowerShell module family for managing Azure resources; replaced AzureRM.
- **Context:** the account, tenant and subscription the Az cmdlets act on.
- **Tenant / subscription / resource group:** the directory / the billing container / the lifecycle folder for resources.
- **Managed identity:** an Azure-provided identity for a resource, with no stored secret.
- **Service principal:** an Entra ID identity for software; authenticates with a certificate, a secret or a federated token.
- **Workload identity federation:** trusting short-lived tokens from an external issuer (such as a CI system) instead of storing a secret.
- **PSResourceGet:** the module that installs PowerShell modules and scripts (`Install-PSResource`).
- **Idempotent script:** safe to run repeatedly; the second run changes nothing.
- **Tag:** a name-value label on a resource, used for ownership, cost and cleanup.

## 5. Architecture and working principles

```mermaid
%% C07-D08 Az module authentication options
%% Used in: C07-L18. Alt text: A decision tree for signing in with Connect-AzAccount. A person at a keyboard uses interactive sign-in, or device-code authentication when there is no browser. Unattended code running in Azure uses a managed identity. Unattended code in a CI pipeline uses workload identity federation with no stored secret. Other unattended code uses a service principal with a certificate, or a secret fetched from a vault as the last resort.
flowchart TD
    Q["Who or what is signing in?"] --> H{"A person<br/>at a keyboard?"}
    H -- "yes" --> B{"Browser available<br/>on this machine?"}
    B -- "yes" --> I["Connect-AzAccount<br/>interactive; MFA applies"]
    B -- "no (SSH, container)" --> DC["Connect-AzAccount<br/>-UseDeviceAuthentication<br/>code entered on another device"]
    H -- "no: unattended" --> A{"Where does the code run?"}
    A -- "inside Azure<br/>(VM, Function, Automation)" --> MI["Connect-AzAccount -Identity<br/>managed identity: no secret"]
    A -- "CI pipeline with an<br/>OIDC token (GitHub, Azure DevOps)" --> WIF["Connect-AzAccount -ServicePrincipal<br/>-FederatedToken<br/>workload identity federation: no secret"]
    A -- "elsewhere<br/>(on-premises server)" --> SP{"Can it hold a certificate?"}
    SP -- "yes" --> CERT["Service principal with certificate<br/>-CertificateThumbprint"]
    SP -- "no" --> SEC["Service principal with a secret<br/>read from a vault at run time<br/>rotate and expire it"]
    I --> CTX["Context: account, tenant, subscription<br/>Get-AzContext / Set-AzContext"]
    DC --> CTX
    MI --> CTX
    WIF --> CTX
    CERT --> CTX
    SEC --> CTX
```

*Figure C07-D08: choosing how to sign in with the Az module. Every route ends in the same place: a context that the Az cmdlets use.*

How to read it:

1. Ask first **who or what** is signing in. A human can answer an MFA prompt; software cannot.
2. A person with a browser signs in interactively; a person without one (SSH session, container) uses a device code.
3. Unattended code inside Azure uses a **managed identity**: Azure supplies the identity, so there is nothing to protect.
4. Unattended code in a CI pipeline uses **workload identity federation**: the pipeline presents a short-lived token that the app registration was configured to trust.
5. Unattended code elsewhere uses a **service principal**, with a certificate if the host can protect one; the client secret route is the last resort and needs a vault and rotation.
6. Whatever the route, the result is a **context** (account, tenant, subscription). The rest of the script, and every Az cmdlet, uses only the context.

*Alt text: a decision tree from "who is signing in" to six sign-in modes, all ending in one context.*

What happens inside a typical Az call, for example `New-AzResourceGroup`:

1. The cmdlet reads the **context** to find the account, tenant and subscription, and obtains an **access token** from Entra ID (cached; refreshed when it expires, roughly hourly).
2. It builds a request to the **Azure Resource Manager (ARM)** REST API: a `PUT` to `.../subscriptions/<id>/resourceGroups/<name>` with the location and tags, authenticated with the token.
3. ARM checks **RBAC**: does the identity have a role (for example Contributor) on that scope? If not, you see `AuthorizationFailed` with the missing action.
4. ARM creates or updates the resource and returns the result; the cmdlet converts the JSON into an object (`PSResourceGroup`) with properties such as `ResourceGroupName`, `Location`, `Tags` and `ProvisioningState`.
5. Long operations return an operation URL that the cmdlet polls; with `-AsJob` that polling happens in a background job.

Knowing this explains the three classes of Azure errors: *authentication* (no valid token or wrong tenant), *authorisation* (the identity lacks a role on that scope) and *resource* errors (name taken, quota exceeded, invalid parameter).

## 6. Real-world engineering examples

Illustrative scenarios.

- **The lab that kept billing.** A training team created a resource group per course with a script that had no tags. Eight months later finance found 31 abandoned groups with premium disks. The fix was a mandatory `owner` and `delete-by` tag in the script and a nightly job that reports (and after review deletes) expired groups.
- **The migration that stalled on a secret.** An operations team ran `Invoke-AzUpgradeModulePlan` on 140 scripts and most worked. About twenty failed in CI because they relied on an old interactive `Login-AzureRmAccount` with a saved profile file. Replacing it with workload identity federation removed both the failures and a stored credential.
- **Right subscription, wrong day.** A script switched subscription with `Select-AzSubscription` read from a file that a colleague edited from production to test and back. A parameter with validation and a printed "Subscription: ..." line at the start of every run ended the confusion.
- **Managed identity for the nightly report.** A report that read blob storage ran from an Azure VM. Using the VM's managed identity with the Storage Blob Data Reader role meant there was no secret in the script, the repository or the VM.
- **Module bloat in CI.** A pipeline spent four minutes per run installing the full `Az` roll-up to call two cmdlets. Installing `Az.Accounts` and `Az.Resources` only, and caching the module folder, cut it to seconds.
- **Idempotence saves a rerun.** A provisioning script failed halfway on a quota error. Because every step was "get, then create", the engineer raised the quota and simply ran the script again; it created only what was missing.

## 7. Technical demonstration

**What was and was not run.** The Az module and an Azure subscription were **not available** on the authoring machine, so no Az cmdlet was executed against Azure and no output below comes from Azure. What *was* run, on Windows 11 with Windows PowerShell 5.1.26100.9711, is the lab's offline harness: static checks of the script using the PowerShell parser, and runs of the script against in-memory stand-ins for the Az cmdlets whose parameters mirror the real ones. Azure commands are shown with the behaviour documented by Microsoft; treat their output as expected, not recorded.

### 7.1 The legacy script and what is wrong with it

```powershell
Login-AzureRmAccount
Select-AzureRmSubscription -SubscriptionId '11111111-2222-3333-4444-555555555555'

$rg = 'brewbase-lab-rg'
New-AzureRmResourceGroup -Name $rg -Location 'westeurope'
New-AzureRmStorageAccount -ResourceGroupName $rg -Name 'brewbaselabstore001' -Location 'westeurope' -Type 'Standard_LRS'
Write-Output 'Done'
```

Problems, in the order you will hit them: (1) the four AzureRM cmdlets no longer exist in a current environment; (2) interactive login in a script that must run unattended; (3) a hard-coded subscription ID; (4) `-Type` was replaced by `-SkuName`; (5) no tags, so nobody owns the resources; (6) a second run fails because the group exists; (7) a fixed storage account name that someone else in the world may already own; (8) no cleanup. The lab's `check.ps1` finds problems 1, 3, 4, 5 and 6 automatically. Running it against the untouched legacy file (recorded output, trimmed):

```text
PASS Provision.ps1 exists and parses
FAIL no AzureRM cmdlets remain still uses: Login-AzureRmAccount, Select-AzureRmSubscription, New-AzureRmResourceGroup, New-AzureRmStorageAccount
FAIL no hard-coded subscription GUID False
FAIL subscription comes from a mandatory parameter False
FAIL checks for an existing group before creating it False
FAIL storage uses -SkuName, not -Type False
FAIL both New-* calls pass -Tag False
...
12 check(s) failed
```

### 7.2 The migrated script

The reference solution (`Provision-Az.reference.ps1`, shortened here) signs in nowhere, takes the subscription as a mandatory validated parameter, derives a stable storage account name, tags everything, and creates only what is missing:

```powershell
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$')][string]$SubscriptionId,
    [string]$Location = 'westeurope',
    [string]$ResourceGroupName = 'brewbase-lab-rg',
    [ValidatePattern('^[a-z0-9]{3,12}$')][string]$NamePrefix = 'brewlab',
    [string]$Owner = 'platform-team'
)
$ErrorActionPreference = 'Stop'
if (-not (Get-AzContext)) { throw 'Not signed in. Run Connect-AzAccount first (see the script help).' }
$null = Set-AzContext -SubscriptionId $SubscriptionId

$sha  = [Security.Cryptography.SHA1]::Create()
$hash = ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($SubscriptionId)) | ForEach-Object { $_.ToString('x2') }) -join ''
$storageName = $NamePrefix + $hash.Substring(0, 8)          # stable, lowercase, 3-24 characters
$tags = @{ app = 'brewbase'; env = 'lab'; owner = $Owner; 'delete-by' = (Get-Date).AddDays(1).ToString('yyyy-MM-dd') }

$rg = Get-AzResourceGroup -Name $ResourceGroupName -ErrorAction SilentlyContinue
if (-not $rg) {
    if ($PSCmdlet.ShouldProcess($ResourceGroupName, 'Create resource group')) { $rg = New-AzResourceGroup -Name $ResourceGroupName -Location $Location -Tag $tags }
}
$sa = Get-AzStorageAccount -ResourceGroupName $ResourceGroupName -Name $storageName -ErrorAction SilentlyContinue
if (-not $sa) {
    if ($PSCmdlet.ShouldProcess($storageName, 'Create storage account')) { $sa = New-AzStorageAccount -ResourceGroupName $ResourceGroupName -Name $storageName -Location $Location -SkuName 'Standard_LRS' -Kind 'StorageV2' -Tag $tags }
}
```

The cleanup script (`Remove-Lab.reference.ps1`) deletes the group and then *queries* to prove it:

```powershell
Remove-AzResourceGroup -Name $ResourceGroupName -Force | Out-Null
$left = @(Get-AzResource -ResourceGroupName $ResourceGroupName -ErrorAction SilentlyContinue)
$stillThere = Get-AzResourceGroup -Name $ResourceGroupName -ErrorAction SilentlyContinue
if ($left.Count -eq 0 -and -not $stillThere) { 'Verified: ... are gone' } else { 'NOT CLEAN ...'; exit 1 }
```

### 7.3 Running it offline against the stand-ins (ran)

After `solution.ps1` put the reference scripts in place, `check.ps1` printed (trimmed to the behaviour checks; the `What if` lines are the script's own `ShouldProcess` output):

```text
PASS no AzureRM cmdlets remain
PASS checks for an existing group before creating it
PASS storage uses -SkuName, not -Type
PASS run 1 creates the group and the storage account with tags
PASS run 2 creates nothing (idempotent)
What if: Performing the operation "Create resource group" on target "brewbase-lab-rg".
What if: Performing the operation "Create storage account" on target "brewlabbfd34120".
PASS -WhatIf creates nothing
PASS Remove-Lab.ps1 deletes the group and verifies nothing remains
All checks passed
```

and a manual run of the same scripts against the stand-ins:

```text
Created resource group brewbase-lab-rg
Created storage account brewlabbfd34120
Resource group brewbase-lab-rg already exists
Storage account brewlabbfd34120 already exists
Verified: brewbase-lab-rg and its resources are gone
```

The first two lines are run 1, the next two are run 2 (nothing created), and the last line is the cleanup proof. The storage account name `brewlabbfd34120` is the prefix plus the first eight hex characters of the SHA-1 of the sample subscription ID `0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d`: the same input always gives the same name. Remember that the stand-ins prove the *logic* of the script. They cannot prove that Azure accepts the name (global uniqueness) or the SKU.

### 7.4 Against real Azure (not run here)

With a free account, in PowerShell 7 or Windows PowerShell 5.1:

```powershell
Install-PSResource -Name Az.Accounts, Az.Resources, Az.Storage -Scope CurrentUser -TrustRepository
Connect-AzAccount                                    # or: Connect-AzAccount -UseDeviceAuthentication
Get-AzSubscription | Select-Object Name, Id, TenantId
$sub = '<your subscription id>'                      # never commit real IDs you do not need to share
.\Provision.ps1 -SubscriptionId $sub -WhatIf         # plan only
.\Provision.ps1 -SubscriptionId $sub                 # create
.\Provision.ps1 -SubscriptionId $sub                 # run again: "already exists" twice
Get-AzResource -ResourceGroupName brewbase-lab-rg | Select-Object Name, ResourceType, Location
.\Remove-Lab.ps1                                     # delete and verify
```

Expected: `-WhatIf` prints two `What if` lines; the first real run creates the group and the account; the second prints "already exists" twice; `Get-AzResource` lists one `Microsoft.Storage/storageAccounts` resource; the final script ends with `Verified`. To run migration tooling, install `Az.Tools.Migration` and run `New-AzUpgradeModulePlan` and `Invoke-AzUpgradeModulePlan` on a copy of the legacy script, then compare with the reference. For the budget: `New-AzConsumptionBudget -Name brewbase-lab -Amount 5 -Category Cost -TimeGrain Monthly -StartDate <first of month> -EndDate <later date> -ResourceGroupName brewbase-lab-rg -ContactEmail <your address> -NotificationKey Actual80 -NotificationThreshold 80` (parameters per the `Az.Billing` documentation; confirm with `Get-Help New-AzConsumptionBudget -Full`, and note that creating a budget in a free account may need the portal).

### 7.5 Sign-in modes at a glance (not run here)

```powershell
Connect-AzAccount                                                    # interactive, MFA
Connect-AzAccount -UseDeviceAuthentication                           # prints a code; sign in on another device
Connect-AzAccount -Identity                                          # managed identity, inside Azure
Connect-AzAccount -ServicePrincipal -Tenant $tenant -ApplicationId $app -CertificateThumbprint $thumb
Connect-AzAccount -ServicePrincipal -Tenant $tenant -ApplicationId $app -FederatedToken $oidcToken   # CI, no stored secret
$cred = [pscredential]::new($app, (Get-Secret -Name az-sp-secret))  # last resort: secret from a vault (C07-L11)
Connect-AzAccount -ServicePrincipal -Tenant $tenant -Credential $cred
Get-AzContext | Select-Object Account, @{n='Subscription';e={$_.Subscription.Name}}, @{n='Tenant';e={$_.Tenant.Id}}
```

Note that nothing here contains a secret literal; `Get-Secret` comes from the SecretManagement module covered in C07-L11. The service principal and the federated credential are created in Entra ID, which is Azure/Entra administration (C18) rather than PowerShell.

## 8. Hands-on lab

The full lab is in [`../labs/LAB18_Fix_The_Legacy_AzureRM_Provisioning_Script/README.md`](../labs/LAB18_Fix_The_Legacy_AzureRM_Provisioning_Script/README.md). Summary:

- **Starting state (broken):** `setup.ps1` copies the legacy AzureRM script as `Provision.ps1` and the offline Az stand-ins. `check.ps1` fails.
- **Your task:** migrate the script to Az, take the subscription as a parameter, add idempotence, tags and `-WhatIf`, write `Remove-Lab.ps1` that deletes and verifies; pass the offline checks; then (manual) run it on an Azure free account, create a budget alert, query the result, delete the resource group and prove with `Get-AzResource` that nothing remains.
- **Validation:** `check.ps1` offline (static checks plus a run against stand-ins, twice); in Azure, `Get-AzResource -ResourceGroupName brewbase-lab-rg` returns nothing after cleanup.
- **Cost:** under USD 0.10 if the group is deleted the same day. Set the budget first.
- **Automation level:** `partial` (offline half scripted and run; the Azure half is manual and never uses real credentials in scripts).

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `The term 'Login-AzureRmAccount' is not recognized` | AzureRM era script; AzureRM retired | Migrate to Az (4.7); `Enable-AzureRmAlias` only as a stopgap |
| `Connect-AzAccount` hangs in a script | Interactive sign-in with nobody to answer | Use device code interactively, or a workload identity unattended |
| `AuthorizationFailed ... does not have authorization to perform action` | The identity lacks an RBAC role on that scope | Grant the least role needed (for example Contributor on the resource group), then wait a minute |
| `Please provide a valid tenant or a valid subscription` / wrong subscription | Context points elsewhere | `Get-AzContext`; `Set-AzContext -SubscriptionId ...` from a parameter |
| `StorageAccountAlreadyTaken` / name invalid | Storage names are global, 3-24 lowercase letters and digits | Derive a deterministic unique name; validate with a pattern |
| `A parameter cannot be found that matches parameter name 'Type'` | AzureRM parameter | Use `-SkuName` |
| `ResourceGroupNotFound` on the second command | Group creation failed or `-WhatIf` skipped it | Check the first command's result; in `-WhatIf` mode later steps also skip |
| Everything is slow or the module takes minutes to load | Roll-up `Az` imported | Install and import only `Az.Accounts`, `Az.Resources`, `Az.Storage` |
| A multi-factor authentication prompt or error in automation | A person's account used unattended | Use a service principal, managed or federated identity |
| Resource group deletion stuck or "scope locked" | Resource locks or a dependency | `Get-AzResourceLock`; remove the lock deliberately, then retry |
| Cost keeps appearing after cleanup | Resources outside the group, or billing lag | `Get-AzResource` across the subscription with your tag; check cost analysis next day |
| Module conflicts on install | AzureRM still installed | `Uninstall-AzureRm` (from the migration guide) or uninstall the AzureRM modules |

**General recipe.** (1) `Get-AzContext`: who, which tenant, which subscription? (2) Read the *error class*: authentication, authorisation or resource. (3) Run with `-Debug` or `-Verbose` to see the REST call (secrets are redacted but check before sharing). (4) Reproduce with `-WhatIf` and the smallest command.

## 10. Best practices

- **Never hard-code** subscription IDs, tenant IDs, secrets or names that must be unique; take them as parameters or read them from configuration and a vault.
- **Keep sign-in out of the script** (check `Get-AzContext`, throw if absent) so the caller chooses managed identity, federation or interactive.
- **Prefer identities without secrets**: managed identity inside Azure, federation from CI; otherwise certificates; secrets last, short-lived and in a vault.
- **Least privilege RBAC:** a role on a resource group, not Owner on the subscription.
- **Set the context explicitly** and print it at the start of a run.
- **Get, then create; `-WhatIf` first**; make resource names deterministic.
- **Tag everything** with owner, environment and a `delete-by` date for anything temporary.
- **Install only the Az sub-modules you use** and pin versions in pipelines.
- **End every lab with a verified delete.** Set a budget alert before you start and remember that it warns but does not stop spending.
- **Declare long-lived infrastructure** with Bicep or Terraform (C13) and use Az PowerShell for operations.

## 11. Knowledge check

1. **(Multiple choice)** A script run unattended by a nightly pipeline in GitHub must call Azure with no stored password. Which sign-in is the best fit? a) `Connect-AzAccount` b) `Connect-AzAccount -UseDeviceAuthentication` c) `Connect-AzAccount -ServicePrincipal -FederatedToken $token` d) `Connect-AzAccount -Credential` with a saved password
2. **(Conceptual)** Explain the difference between the Az module and Microsoft Graph PowerShell, and say which module family replaced `AzureAD`/`MSOnline`.
3. **(Output interpretation)** `New-AzStorageAccount` fails with `The storage account named brewbaselabstore001 is already taken.` Explain why a script that worked last month can fail with this today, and how to make the name safe.
4. **(Scenario)** A colleague runs your provisioning script twice. The first run creates the group and storage; the second must not fail or create duplicates. Write the check you would put around `New-AzResourceGroup`.
5. **(Practical)** Convert this to Az and fix its problems: `Login-AzureRmAccount; New-AzureRmStorageAccount -ResourceGroupName rg1 -Name acct1 -Location westeurope -Type Standard_LRS`.
6. **(Scenario)** A pipeline step fails with `AuthorizationFailed ... does not have authorization to perform action 'Microsoft.Resources/subscriptions/resourcegroups/write'`. Is this an authentication or an authorisation problem, and what do you check?
7. **(Decision)** For each task choose Az PowerShell, Azure CLI or Bicep: (a) permanently define a virtual network and ten subnets with a previewable change plan; (b) export every VM with a missing `owner` tag to CSV; (c) a one-line "what subscription am I in" in a Bash script.
8. **(Practical)** After deleting `brewbase-lab-rg`, which two commands prove nothing billable remains in it, and why should you also look at cost analysis the next day?

Answers with explanations: [`../exercises/L18_answers.md`](../exercises/L18_answers.md)

## 12. Practical assignment

**Write the lab janitor.** Write `Remove-ExpiredLabs.ps1` that finds resource groups tagged `env = lab` whose `delete-by` tag (format `yyyy-MM-dd`) is earlier than a given date, and reports them; with `-Remove` it deletes them.

**Acceptance criteria** (tested offline against the lab's Az stand-ins, which you load with `. .\AzMock.ps1; Reset-AzMock`):

- It requires an existing context (`Get-AzContext`) and does not sign in itself.
- Parameter `-AsOf` (a date, default today) makes the logic testable; `-Remove` is a switch; the script supports `-WhatIf` through `ShouldProcess`.
- Groups without tags, with `env` other than `lab`, or with a future `delete-by` date are never touched, including with `-Remove`.
- It emits one object per expired group with `Name`, `DeleteBy` and `Action` (`Reported`, `WouldRemove` or `Removed`).
- With `-Remove -WhatIf`, nothing is deleted; with `-Remove`, only the expired groups are deleted (shown by listing the groups afterwards).
- A short note says what extra check you would add before running it against a real subscription (for example a confirmation list or an allow-list of subscriptions).

Hints (open only after a real attempt): [`../exercises/L18_hints.md`](../exercises/L18_hints.md) · Reference solution (open last): [`../exercises/L18_solution.md`](../exercises/L18_solution.md)

## 13. Lesson summary

- **AzureRM is retired**; use **Az**. **Azure AD** is **Microsoft Entra ID**; **Microsoft Graph PowerShell** replaces AzureAD and MSOnline for the directory.
- Install only the **Az sub-modules** you need with **PSResourceGet** (`Install-PSResource`).
- Sign in by who is asking: **interactive** or **device code** for people, **managed identity** inside Azure, **federation** from CI, **service principal with a certificate** otherwise, a **secret from a vault** as the last resort. All end in a **context**.
- Set the **subscription explicitly**; keep sign-in outside the script.
- Make scripts **idempotent** with get-then-create, deterministic names and `ShouldProcess`; check with `-WhatIf` first.
- **Tag** everything; use `Get-AzResource` and `Remove-AzResourceGroup` for cleanup and prove nothing remains.
- A **budget notifies but does not cap**. Declare durable infrastructure with Bicep or Terraform (C13); use Az PowerShell for operations.

## 14. Further learning

Optional. This lesson is complete without these.

- [PowerShell documentation](https://learn.microsoft.com/en-us/powershell/) (Microsoft): the Azure PowerShell section includes the Az installation, authentication and AzureRM migration guides.
- [Microsoft Azure documentation](https://learn.microsoft.com/en-us/azure/) (Microsoft): resource groups, RBAC, managed identities and cost management background.
- [Azure Administrator Associate (AZ-104) certification page and free learning paths](https://learn.microsoft.com/en-us/credentials/certifications/azure-administrator/) (Microsoft): free structured paths that use Az PowerShell and the CLI.
