# C11-L18 dev, staging and production for orders-api: reference solution

The reference workflow and runner setup are in `labs/LAB18_Dev_Staging_And_Production_For_Orders_API/`.

## Workflow structure

```yaml
name: Deploy orders-api
on:
  push:
    branches: [main]

jobs:
  build:
    runs-on: ubuntu-24.04
    outputs:
      digest: ${{ steps.push.outputs.digest }}
    steps:
      - uses: actions/checkout@v4
      - uses: docker/setup-buildx-action@v3
      - name: Build and push
        id: push
        uses: docker/build-push-action@v6
        with:
          context: orders-api/
          push: true
          tags: ghcr.io/${{ github.repository }}/orders-api:${{ github.sha }}

  deploy-dev:
    needs: build
    runs-on: [self-hosted, linux]
    environment:
      name: dev
      url: http://dev.orders-api.internal
    steps:
      - run: |
          docker pull ghcr.io/${{ github.repository }}/orders-api@${{ needs.build.outputs.digest }}
          DB_URL=${{ vars.DB_URL }} DB_PASSWORD=${{ secrets.DB_PASSWORD }} \
          docker compose -f /app/docker-compose.yml up -d orders-api

  deploy-staging:
    needs: [build, deploy-dev]
    runs-on: [self-hosted, linux]
    environment:
      name: staging
      url: http://staging.orders-api.internal
    steps:
      - run: |
          docker pull ghcr.io/${{ github.repository }}/orders-api@${{ needs.build.outputs.digest }}
          DB_URL=${{ vars.DB_URL }} DB_PASSWORD=${{ secrets.DB_PASSWORD }} \
          docker compose -f /app/docker-compose.yml up -d orders-api

  deploy-production:
    needs: [build, deploy-staging]
    runs-on: [self-hosted, linux]
    environment:
      name: production
      url: http://orders-api.internal
    steps:
      - run: |
          docker pull ghcr.io/${{ github.repository }}/orders-api@${{ needs.build.outputs.digest }}
          DB_URL=${{ vars.DB_URL }} DB_PASSWORD=${{ secrets.DB_PASSWORD }} \
          docker compose -f /app/docker-compose.yml up -d orders-api
```

## Environment configuration

- **dev**: no required reviewers; no branch policy
- **staging**: deployment branch policy: `main`; no required reviewers (optional: QA lead)
- **production**: required reviewer: ops lead; deployment branch policy: `main`; wait timer: 5 minutes

## Marking the lab

- All three environments show the same digest at `/version`.
- Production shows an approval event in the deployment history (the approval by the required reviewer).
- A workflow triggered from a feature branch is refused at the staging environment's branch policy check ("Branch policy check failed").
- The deploy jobs run on the ephemeral self-hosted runner (the runner name appears in the job log header).
