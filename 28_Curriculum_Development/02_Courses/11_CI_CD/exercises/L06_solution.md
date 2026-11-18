# C11-L06 Lab solution guide

This guide walks through the C11-LAB06 lab: standing up Nexus CE with Docker Compose and configuring npm, NuGet, PyPI and Docker repositories for the Brewbase services.

## Part 1 — Start Nexus CE

```yaml
# docker-compose.yml (key parts)
services:
  nexus:
    image: sonatype/nexus3:3.70.1
    ports:
      - "8081:8081"   # Nexus UI and npm/NuGet/PyPI
      - "5000:5000"   # Docker group repository (HTTP connector)
      - "5001:5001"   # Docker hosted repository (HTTP connector)
    volumes:
      - nexus-data:/nexus-data
    environment:
      INSTALL4J_ADD_VM_PARAMS: "-Xms2703m -Xmx2703m -XX:MaxDirectMemorySize=2703m"
volumes:
  nexus-data:
```

```bash
docker compose up -d
# Wait ~2 min for Nexus to start
docker compose exec nexus cat /nexus-data/admin.password  # initial admin password
```

## Part 2 — Bootstrap via REST API

After logging in and changing the admin password:

```bash
NEXUS=http://localhost:8081
AUTH="admin:<new-password>"

# Create npm proxy
curl -s -u "$AUTH" -X POST "$NEXUS/service/rest/v1/repositories/npm/proxy" \
  -H "Content-Type: application/json" -d '{
    "name": "npm-proxy", "online": true,
    "storage": {"blobStoreName": "default"},
    "proxy": {"remoteUrl": "https://registry.npmjs.org", "contentMaxAge": 1440},
    "httpClient": {"blocked": false, "autoBlock": true},
    "negativeCache": {"enabled": true, "timeToLive": 1440}
  }'

# Create npm hosted
curl -s -u "$AUTH" -X POST "$NEXUS/service/rest/v1/repositories/npm/hosted" \
  -H "Content-Type: application/json" -d '{
    "name": "npm-hosted", "online": true,
    "storage": {"blobStoreName": "default", "writePolicy": "ALLOW_ONCE"}
  }'

# Create npm group
curl -s -u "$AUTH" -X POST "$NEXUS/service/rest/v1/repositories/npm/group" \
  -H "Content-Type: application/json" -d '{
    "name": "npm-group", "online": true,
    "storage": {"blobStoreName": "default"},
    "group": {"memberNames": ["npm-hosted", "npm-proxy"]}
  }'
```

Repeat for NuGet and PyPI (replace `npm` with `nuget` or `pypi` in the endpoint paths and adjust the `proxy.remoteUrl`).

## Part 3 — Configure build tools

**.npmrc** (in `web/`):
```
registry=http://localhost:8081/repository/npm-group/
//localhost:8081/repository/npm-group/:_authToken=<user-token>
```

**pip.conf** (in `worker/`):
```ini
[global]
index-url = http://ci-reader:<token>@localhost:8081/repository/pypi-group/simple
trusted-host = localhost
```

**nuget.config** (in `orders-api/`):
```xml
<configuration>
  <packageSources>
    <add key="nexus-nuget" value="http://localhost:8081/repository/nuget-group/index.json" />
  </packageSources>
  <packageSourceCredentials>
    <nexus-nuget>
      <add key="Username" value="ci-reader" />
      <add key="ClearTextPassword" value="<token>" />
    </nexus-nuget>
  </packageSourceCredentials>
</configuration>
```

## Part 4 — Verify offline caching

```bash
# Seed the cache with a build
cd web && npm install

# Block outbound traffic from the build container
docker network create --internal nexus-isolated

# Verify the build still works without internet
docker run --rm --network nexus-isolated \
  -v "$(pwd):/app" -w /app \
  --add-host "localhost:host-gateway" \
  node:22-alpine npm install --prefer-offline
```

If the cache was seeded, the second install completes without reaching npmjs.org.

## Part 5 — Publish a package and an image

```bash
# Publish an internal npm package
npm publish --registry http://localhost:8081/repository/npm-hosted/

# Push an image to the Docker hosted repository
docker tag brewbase/web:dev localhost:5001/brewbase/web:dev
docker push localhost:5001/brewbase/web:dev
```

Verify in the Nexus UI: Browse > npm-hosted shows the package; Browse > docker-hosted shows the image.

## Common mistakes and fixes

| Mistake | Fix |
|---|---|
| `docker push` returns "access forbidden" | Add `ci-publisher` user with `nx-repository-write` on docker-hosted only |
| `npm install` resolves from npm-proxy before npm-hosted | In the group member order, move npm-hosted above npm-proxy |
| Nexus takes >3 min to start | The JVM needs 2703 MB heap; check `docker stats` to confirm memory was allocated |
| `pip install` returns 401 from pypi-group | pip requires the token in the URL (`http://user:token@host/...`) or in `.netrc` |
