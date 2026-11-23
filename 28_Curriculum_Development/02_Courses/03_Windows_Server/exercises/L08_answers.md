# L08 Knowledge Check — Answers

1. **What is the difference between a forest and a domain in Active Directory?**
   A forest is the outermost security and schema boundary — all domains within a forest share the same schema, configuration, and trust each other automatically. A domain is an administrative boundary within a forest; it has its own domain controllers, Group Policy, and account namespace. A forest can contain one or more domains. For most organisations, a single-domain forest is sufficient.

2. **What is a global catalog and why do clients need it at logon?**
   A global catalog (GC) is a domain controller that holds a full, writable copy of all objects in its own domain plus a read-only partial copy of all objects in every other domain in the forest. During logon, Windows checks universal group membership (which can span domains), and only the GC holds that information. Without a reachable GC, logon may fail or be severely delayed. In a single-domain forest, every DC is typically made a GC.

3. **Name the five FSMO roles and their scope (forest-wide or domain-wide).**
   Forest-wide: Schema Master (sole DC that can write schema changes), Domain Naming Master (authorises adding/removing domains from the forest). Domain-wide: PDC Emulator (time authority, password changes, legacy client support), RID Master (allocates RID pools to DCs so they can create new security principals), Infrastructure Master (maintains cross-domain object references; should not be on a GC in a multi-domain forest).

4. **What three events cause Kerberos to fail and fall back to NTLM?**
   (1) Time skew greater than 5 minutes between client and KDC — Kerberos tickets include timestamps and expire if the clocks differ by more than the default tolerance. (2) The target server cannot be found by its proper DNS name (Kerberos SPNs are DNS-based). (3) The target service's SPN is not registered in AD — the KDC cannot issue a service ticket for an unknown SPN.

5. **Why should you never use .local as an AD domain name?**
   .local is used by mDNS (Multicast DNS) — the protocol used by Apple Bonjour, Linux Avahi, and many IoT devices for zero-configuration networking. If your AD domain is corp.local, every mDNS query on the network will conflict with AD DNS queries. Apple devices in particular will have trouble resolving resources. Use a subdomain of a domain you own (corp.brewbase.com) or .test for isolated lab environments.

6. **What SRV record do clients query to find a domain controller?**
   `_ldap._tcp.<domain>` SRV records list the LDAP port (389) and the hostnames of domain controllers. For example: `_ldap._tcp.corp.brewbase.test`. Clients also query `_kerberos._tcp.<domain>` for Kerberos (port 88) and `_gc._tcp.<forest>` for global catalog servers (port 3268). These SRV records are created automatically when a DC is promoted.

7. **Where is the Active Directory database stored on a domain controller?**
   In `C:\Windows\NTDS\NTDS.dit` by default. The database consists of NTDS.dit (the main database), EDB*.log (transaction logs), and EDB.chk (the checkpoint file). Moving these files requires the AD DS service to be stopped. Never copy or restore NTDS.dit manually — use supported DC restoration procedures (wbadmin or Recycle Bin).

8. **What is the tombstone lifetime and why does it matter for DC restore?**
   The tombstone lifetime (default 180 days in Windows Server 2003+) is the period during which deleted objects are kept in the directory as "tombstones" before being permanently purged. If you restore a DC from a backup older than the tombstone lifetime, the restored DC will have objects that have been deleted and purged from other DCs. When replication resumes, the restored DC will try to re-create those objects (called "lingering objects"), which can corrupt the directory. Never restore a DC from a backup older than the tombstone lifetime; rebuild from scratch instead.
