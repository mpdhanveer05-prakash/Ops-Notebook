=== Request BB-2230: onboard the Brewbase ops and dev engineers ===================
From: Head of Engineering                       Server: ubu1 (and later rocky1)

1. Create two groups: ops and dev.
2. Create four people, each with a home directory and /bin/bash as login shell:
     asha  "Asha Rao"     group ops
     ravi  "Ravi Menon"   group ops
     lena  "Lena Okafor"  group dev
     tom   "Tom Becker"   group dev
   Give each a temporary password and make them change it at their first login.
3. Members of ops may restart ONLY these two services with sudo, nothing else:
     brewbase-web.service   brewbase-orders.service
   (The services are installed in C02-L11; the rule is needed before then.)
   dev members get no sudo rights.
4. Create a service account "brewbase" (comment "Brewbase services") for the
   applications: a system account, no interactive login, home /var/lib/brewbase.
5. Offboarding: Tom has left. After step 2, remove his account and home directory.
=================================================================================
