# C07-L17 Desired State Configuration: knowledge check answers

1. **d) Get and Test.** Both are read-only: Get reports the current state and Test compares it with the desired state. The engine calls them freely, on every pass and every monitor interval, and relies on them changing nothing. Only Set changes the system, and the engine calls it only when Test returned false.

2. **Script versus declarative.** A script says "install IIS, create the folder, create the site"; run on a server that already has the folder it fails or creates a duplicate, and it cannot say whether the server matches the intent. A declarative configuration says "IIS is present, the folder exists, a site listens on 8080"; the engine tests each statement and changes only what is wrong. A configuration applied every 15 minutes will run against machines that are already correct almost every time, so each resource must be **idempotent**: a second application must be a no-op. Without idempotence you would restart services, rewrite files and fail on "already exists" four times an hour.

3. **Between lines 3 and 4** something outside DSC changed the managed item (drift), for example someone edited the registry value or deleted the file by hand, so Test went from true to false. The engine will call **Set** for that resource (in `ApplyAndAutoCorrect` mode, or when you re-apply) and the next Test returns true again (line 5). In `ApplyAndMonitor` mode or `dsc config test` it would only report the drift.

4. **Compiling versus applying.** Compiling a configuration (`BrewbaseWeb -OutputPath .\mof`) only runs PowerShell code that writes a text MOF file. It touches no system state, so a standard user can do it. `Start-DscConfiguration` sends the MOF to the Local Configuration Manager, which runs as `SYSTEM` and changes the machine (features, services, registry, files), so the call goes through CIM/WMI and needs an elevated (administrator) session. Open an elevated Windows PowerShell and rerun.

5. **DSC 1.1 versus DSC v3** (any three): engine: 1.1 has the LCM, a service built into Windows that applies and monitors; v3 is a stand-alone command (`dsc`) with no resident engine, so you schedule it. Document: 1.1 compiles PowerShell `Configuration` blocks into MOF text; v3 uses JSON or YAML documents directly. Platforms: 1.1 is Windows PowerShell 5.1 only; v3 runs on Windows, Linux and macOS. Resources: 1.1 resources are PowerShell modules or MI providers; v3 resources are commands described by manifests and can be written in any language, with adapters for PowerShell resources. Status: 1.1 is maintained but no longer developed; v3 is the actively developed generation.

6. **Two tools fighting.** The vendor agent and DSC alternately set the same value, so the machine flips between two states and the LCM reports a change on every cycle. Resolution: (a) switch the node (or just that resource) to monitor mode (`ApplyAndMonitor`) or remove the resource from the configuration if the agent legitimately owns that value; (b) agree one owner: configure the agent to use the desired value, or change the desired value in the configuration to what the agent needs. Also investigate with the vendor why the agent changes it on every start.

7. **File resource fragment.**

   ```powershell
   File HealthFile {
       DestinationPath = 'C:\inetpub\brewbase\health.txt'
       Contents        = 'ok'
       Ensure          = 'Present'
       DependsOn       = '[File]SiteFolder'
   }
   ```

   `DependsOn` takes the string `'[ResourceType]InstanceName'`, here the `File` instance named `SiteFolder`. `Contents` is the text; the resource's `Type` defaults to `File`.

8. **Decision.** (a) **Azure Machine Configuration**: audit and optional remediation across hundreds of Arc-enabled servers with central compliance reporting is exactly its purpose. (b) **DSC v3** (or Ansible if the pipeline already runs it): one cross-platform tool with a small footprint that a pipeline can call, no LCM needed. (c) **DSC 1.1**: the three hosts already have MOF files and Windows PowerShell 5.1; migrating three legacy servers is not worth a new toolchain, and Windows Server 2016 is the kind of host where 1.1 is already present.
