# L03 Knowledge Check — Hints

1. Consider what protocol allows PowerShell to connect to remote machines over the network. WAC uses the same transport.

2. RSAT on Windows 11 is not a downloadable installer — it uses a Windows built-in mechanism for optional capabilities. Check Settings → System → Optional features.

3. The standard Server Manager cmdlet for adding and removing roles is Install-WindowsFeature (available when the RSAT management tools are installed on the client).

4. Think about where each tool runs: Server Manager is a local desktop application; WAC is a web service you access through a browser. One is a newer, extensible replacement for the other.

5. "On Demand" means you download only what you need. Consider how Windows 10/11 makes optional system components available without including them in the base installation.

6. Get-WindowsCapability lists both installed and available capabilities. Add a filter for State to show only installed ones.

7. WAC runs fine on Server Core but initial setup (the .msi wizard, certificate selection) is easier with a GUI. The design also separates the management plane from the servers it manages.

8. WinRM listeners are created on two ports: one for plain HTTP and one for HTTPS. The plain HTTP port is in the 5900s range.
