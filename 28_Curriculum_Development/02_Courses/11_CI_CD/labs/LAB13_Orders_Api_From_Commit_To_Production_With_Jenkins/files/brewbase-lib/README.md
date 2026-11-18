# brewbase-lib

Jenkins shared library for the Brewbase pipelines (C11-LAB13). Tag every release (`v1`, `v1.1`) and load it with `@Library('brewbase-lib@v1') _`.

- `vars/deployToHost.groovy`: SSH deploy of a digest-pinned image to a Compose host
- `vars/smokeTest.groovy`: health and version check
- `vars/notifyDeployment.groovy`: deployment record, archive and webhook
- `src/org/brewbase/ImageRef.groovy`: parse and print `registry/repo@sha256:...`
- `resources/org/brewbase/deploy-compose.sh`: the script that runs on the target host
