# L03 Knowledge Check — Solutions

1. WAC's browser-to-gateway communication uses HTTPS (port 443 by default). The gateway-to-server communication uses WinRM over port 5985 (HTTP) or 5986 (HTTPS). In a domain environment this is secured with Kerberos; outside a domain, certificate or NTLM authentication is used. WAC never exposes WinRM directly to the browser — the gateway acts as a proxy.

2. On Windows 11: Settings → System → Optional features → View features → type "RSAT". Alternatively use PowerShell with Add-WindowsCapability. Each RSAT tool is a separate optional feature with a name like `Rsat.ActiveDirectory.DS-LDS.Tools~~~~0.0.1.0`. The trailing version segment `0.0.1.0` is required. List all available RSAT names with `Get-WindowsCapability -Online -Name RSAT*`.

3. `Install-WindowsFeature -Name DNS -ComputerName DC01 -IncludeManagementTools`. The `-IncludeManagementTools` switch also installs the management snap-ins and PowerShell modules for the role on the target server. Omit `-ComputerName` to install locally.

4. Server Manager is a mature, stable tool in maintenance mode — Microsoft fixes bugs but adds no new features. WAC is actively developed with new extensions and integration with Azure Arc, Azure Monitor, and security tools. For new environments, WAC is the preferred interactive management tool. Server Manager remains useful for quick multi-server dashboards when you do not want to open a browser.

5. Features on Demand separate optional components from the base Windows installation. The base install is smaller, and components are downloaded from Windows Update or a local source when needed. RSAT was previously a downloadable .msi installer on Windows 7/8/10 (1803 and earlier); from Windows 10 1809 it became a Feature on Demand, allowing per-component installation.

6. `Get-WindowsCapability -Online -Name RSAT* | Where-Object State -eq Installed | Select-Object Name`. This lists the display name of every installed RSAT capability. To see all available (not just installed) capabilities, remove the Where-Object filter.

7. The WAC service itself is not coupled to the Desktop Experience installation — it runs as a Windows service. However, the .msi installer has a GUI wizard and the certificate binding configuration benefits from having IIS Manager or a Certificate MMC available. APP01 as the management server also follows the tiered administration pattern: management tools live on the management tier (APP01), not on the domain controllers (Tier 0 assets).

8. Port 5985 for HTTP, port 5986 for HTTPS. In production, WinRM over HTTP is acceptable within a domain because traffic is Kerberos-authenticated and the channel is encrypted at the Kerberos level. Outside a domain, use HTTPS (5986) with a certificate to encrypt the channel. Configure the firewall to allow these ports only from management subnets.
