# L09 Knowledge Check — Answers

1. **What PowerShell cmdlet creates a new AD forest and promotes the first DC?**
   `Install-ADDSForest`. It is in the ADDSDeployment module, which is installed as part of the AD-Domain-Services Windows feature. Key parameters: -DomainName (the FQDN), -DomainNetBiosName, -ForestMode and -DomainMode (functional levels), -InstallDns (creates the AD-integrated DNS zone), -SafeModeAdministratorPassword (the DSRM password).

2. **What is the DSRM password used for?**
   The Directory Services Restore Mode password is used to log on to a domain controller when it is booted into DSRM (a special offline mode). DSRM is used for AD offline maintenance: compacting the NTDS.dit database, performing authoritative restores of deleted objects, and running ntdsutil for database repair. DSRM accounts are local to the DC and are not affected by AD password policies or replication — each DC has its own DSRM password.

3. **What command verifies that Active Directory replication is healthy?**
   `repadmin /replsummary` shows a table of all DCs, the number of naming contexts they replicate, and whether any replication attempts have failed. For detailed replication status: `repadmin /showrepl`. For a comprehensive DC health check: `dcdiag /v` (runs 30+ tests including DNS, replication, services, and connectivity).

4. **Why should DC02 point to DC01 for DNS before the second promotion?**
   The Install-ADDSDomainController cmdlet must locate the existing domain by querying its DNS SRV records (_ldap._tcp.corp.brewbase.test). These records exist only in the AD-integrated DNS zone on DC01. If DC02 is pointing to an external DNS server (or no DNS server), it cannot find the domain and promotion fails with a "domain not found" error.

5. **What is the time skew tolerance for Kerberos authentication?**
   5 minutes (300 seconds) by default. If the clock difference between a client and the KDC exceeds 5 minutes, Kerberos rejects the authentication request (error KRB_AP_ERR_SKEW) to prevent replay attacks. The domain time hierarchy (NTP → PDC Emulator → all DCs → all members) keeps clocks synchronised within seconds.

6. **How do you join a Windows machine to the domain from PowerShell?**
   `Add-Computer -DomainName "corp.brewbase.test" -Credential (Get-Credential CORP\Administrator) -Restart`. The -Restart parameter reboots the machine after joining. On Server Core, joining can also be done via sconfig option 1 (Domain/Workgroup), or in the unattended build script using Add-Computer with stored credentials.

7. **What does `repadmin /replsummary` show?**
   A tabular summary of AD replication for each domain controller: the source and destination DC names, the number of naming contexts being replicated, the number of failed attempts, the largest delta (time since last successful replication), and the total number of changes replicated. A healthy output shows 0 failures and all deltas within a few minutes for intra-site replication.

8. **Which DC should be configured as the authoritative NTP time source?**
   The PDC Emulator (DC01 in the lab). Configure it to synchronise from an external NTP source (time.windows.com or pool.ntp.org) with `w32tm /config /manualpeerlist:"time.windows.com,0x8" /syncfromflags:manual /reliable:yes /update`. All other DCs and domain members automatically synchronise from the PDC Emulator through the domain time hierarchy (NT5DS mode).
