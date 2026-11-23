# L08 Knowledge Check — Hints

1. Think of a forest as the outermost container and a domain as a subdivision within it. What do all domains in a forest share? What boundaries does a domain provide?

2. A global catalog holds data from multiple domains. What information does Windows need at logon time that might span multiple domains?

3. FSMO stands for Flexible Single Master Operations. Five roles prevent write conflicts. Two are forest-wide (concern the forest structure and schema); three are per-domain.

4. Kerberos is time-sensitive and uses DNS names. Think about what could go wrong with time, DNS, and service registration.

5. .local is already used by another protocol. Research what mDNS uses .local for and what happens when two services claim the same name.

6. AD registration uses service resource records (SRV) in DNS. Look up the standard DNS SRV format and what service name AD uses for LDAP.

7. NTDS stands for NT Directory Services. The .dit extension stands for Directory Information Tree. The database lives in a Windows system folder.

8. A tombstone is a marker left after deletion. The lifetime is the period before the marker is itself removed. What happens if a backup is restored after the markers are gone?
