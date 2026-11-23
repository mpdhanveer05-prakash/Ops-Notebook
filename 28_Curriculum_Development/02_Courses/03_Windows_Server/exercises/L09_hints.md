# L09 Knowledge Check — Hints

1. The cmdlet is in the ADDSDeployment module. Its name describes exactly what it does: install the AD DS forest.

2. DSRM is a special boot mode. Its password is for logging in when the AD DS service is not running. When would you need to log on to a DC without AD running?

3. repadmin is the tool for replication administration. The /replsummary switch gives an overview. What other tool runs comprehensive DC health tests?

4. The promotion script must find the domain to join. How does it find the domain? What is required for that lookup to work?

5. Kerberos timestamps have a tolerance window to allow for small clock differences between client and server. The default is a standard value documented in the Kerberos RFC.

6. Add-Computer joins a machine to a domain. The -DomainName parameter specifies the domain. What else do you need to prove you have permission to join machines?

7. repadmin /replsummary gives a "summary" — that is, it aggregates the replication state for all DCs in a table format showing successes and failures.

8. The PDC Emulator is the designated time authority within the domain. For it to be a reliable source, it needs to synchronise from outside the domain.
