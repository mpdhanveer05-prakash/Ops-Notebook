# C11-L20 Automated releases and a feature flag for orders-api: reference solution

The reference workflow and `flagd` configuration are in `labs/LAB20_Automated_Releases_And_A_Feature_Flag_For_Orders_API/`.

## Conventional Commits and release-please

Release-please workflow (`.github/workflows/release-please.yml`):

```yaml
name: Release please
on:
  push:
    branches: [main]

permissions:
  contents: write
  pull-requests: write

jobs:
  release-please:
    runs-on: ubuntu-24.04
    steps:
      - uses: googleapis/release-please-action@v4
        with:
          release-type: node
          package-name: orders-api
```

After merging two commits (`feat: add order notes field` and `fix: correct tax rounding`), release-please opens a PR titled "chore(main): release 1.1.0" with an auto-generated `CHANGELOG.md`. Merging the release PR creates the tag `v1.1.0` and the GitHub Release.

## Feature flag with OpenFeature and flagd

`flagd` flag definition (`flags.json`):

```json
{
  "flags": {
    "order-cancellation": {
      "state": "ENABLED",
      "variants": {
        "on": true,
        "off": false
      },
      "defaultVariant": "off"
    }
  }
}
```

Start flagd:
```bash
docker run -p 8013:8013 ghcr.io/open-feature/flagd:v0.11.0 \
  start --uri file:/etc/flagd/flags.json \
  -v /path/to/flags.json:/etc/flagd/flags.json
```

Application code (Node.js):
```javascript
const { OpenFeature } = require('@openfeature/server-sdk');
const { FlagdProvider } = require('@openfeature/flagd-provider');
OpenFeature.setProvider(new FlagdProvider({ host: 'localhost', port: 8013 }));
const client = OpenFeature.getClient();
// In the route handler:
const enabled = await client.getBooleanValue('order-cancellation', false);
```

To enable the flag without redeploying: update `defaultVariant` from `"off"` to `"on"` in `flags.json`. flagd reloads the file automatically.

## Marking the lab

- Two merged Conventional Commit messages produce the correct next version (patch → minor if one is `feat:`).
- The release PR contains a `CHANGELOG.md` with entries for each commit.
- The GitHub Release is published with the image digest attached as an asset.
- Calling `GET /api/v1/orders/<id>/cancel` returns 404 when the flag is `off` and 200 when the flag is `on`, without redeploying.
