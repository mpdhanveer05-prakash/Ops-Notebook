# C12-L08 Containerise the Brewbase inventory API with a multi-stage build: reference solution and marking notes

`labs/LAB08_Containerise_The_Brewbase_Inventory_API/solution.sh` writes these files (and measures when Docker is available).

## Dockerfile.single

```dockerfile
FROM mcr.microsoft.com/dotnet/sdk:10.0
WORKDIR /src
COPY . .
RUN dotnet publish -c Release -o /app
ENV ASPNETCORE_HTTP_PORTS=5000
EXPOSE 5000
ENTRYPOINT ["dotnet", "/app/InventoryApi.dll"]
```

## Dockerfile

```dockerfile
# syntax=docker/dockerfile:1
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY InventoryApi.csproj ./
RUN --mount=type=cache,target=/root/.nuget/packages \
    dotnet restore
COPY . .
RUN --mount=type=cache,target=/root/.nuget/packages \
    --mount=type=secret,id=feed_token \
    if [ -s /run/secrets/feed_token ]; then echo "feed token available ($(wc -c < /run/secrets/feed_token) bytes)"; fi && \
    dotnet publish -c Release -o /out --no-restore

FROM mcr.microsoft.com/dotnet/aspnet:10.0-noble-chiseled AS final
WORKDIR /app
COPY --from=build /out ./
ENV ASPNETCORE_HTTP_PORTS=5000
EXPOSE 5000
USER $APP_UID
ENTRYPOINT ["dotnet", "InventoryApi.dll"]
```

## .dockerignore

```text
.git
bin
obj
feed_token.txt
Dockerfile*
.dockerignore
```

## Results table

The learner's own numbers go in `results.csv`. There is no reference set of timings or sizes, because they depend on the machine, the network, the tags and the date. Marking therefore rests on the **structure and the evidence**, not on specific numbers:

| Item | What a full-mark answer shows |
|---|---|
| Sizes | Two byte counts from `docker image inspect`, multi-stage under 30 percent of single-stage, or an honest explanation if not met |
| Times | Four numbers (single cold/warm, multi cold/warm) from `time docker build`, with warm clearly below cold for the multi-stage build and a mention of the `CACHED` steps |
| Secret | `docker history --no-trunc` search for the token prints 0; the Dockerfile has no `ARG`, `ENV` or `COPY` for it |
| Cache order | `COPY InventoryApi.csproj` and `dotnet restore` before `COPY . .` |
| Runtime | Final image is chiseled `aspnet`, `USER $APP_UID`, `/healthz` answers on 5000 |

## Marking notes

- `check.sh` verifies the static properties offline and, with Docker, the real sizes, the history search, the run test and the absence of a shell in the final image.
- When Docker is unavailable, `solution.sh` writes placeholder numbers marked `ILLUSTRATIVE VALUES, NOT MEASURED`. They exist only to let the structural checks run and must not be reported as results.
- Accept a `runtime`-based final stage only if the learner explains why; the syllabus asks for a chiseled runtime base. Accept `--no-restore` omitted if the build still passes, with a note that restore then runs in the publish step.
- Verification status: the stand-in application was built and published with the .NET 10 SDK and exercised on the authoring machine; the Dockerfiles themselves and all Docker commands were **not** run (Docker was not installed). The tag names (`sdk:10.0`, `aspnet:10.0-noble-chiseled`) should be confirmed against the .NET container documentation before the lab is marked validated.
