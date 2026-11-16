# C12-L08 Containerise the Brewbase inventory API with a multi-stage build: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the single-stage "before" image</summary>

`Dockerfile.single` is intentionally simple: one `FROM` on the SDK image, `COPY . .`, `dotnet publish -c Release -o /app`, set `ASPNETCORE_HTTP_PORTS=5000`, exec-form `ENTRYPOINT ["dotnet", "/app/InventoryApi.dll"]`. Build it first so you have something to compare with.
</details>

<details>
<summary>Hint 2: the two stages</summary>

Stage one: `FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build`. Stage two: `FROM mcr.microsoft.com/dotnet/aspnet:10.0-noble-chiseled AS final`. Publish into `/out` in stage one and copy it with `COPY --from=build /out ./` in stage two. The last stage is the image you ship.
</details>

<details>
<summary>Hint 3: cache order</summary>

In the build stage copy only `InventoryApi.csproj`, run `dotnet restore`, then `COPY . .`, then `dotnet publish --no-restore`. Add `--mount=type=cache,target=/root/.nuget/packages` to **both** `RUN` lines so the packages are available to both.
</details>

<details>
<summary>Hint 4: the secret</summary>

Add `--mount=type=secret,id=feed_token` to the publish `RUN` line and read `/run/secrets/feed_token` inside it. On the command line pass `--secret id=feed_token,src=feed_token.txt`. Do not use `ARG` or `ENV` for the token and do not `COPY` the file (list `feed_token.txt` in `.dockerignore`).
</details>

<details>
<summary>Hint 5: running as non-root on a chiseled image</summary>

Use `USER $APP_UID` in the final stage. There is no shell, so no `RUN` is possible in that stage; everything must be prepared in the build stage. The service listens on port 5000 because the Dockerfile sets `ASPNETCORE_HTTP_PORTS=5000`.
</details>

<details>
<summary>Hint 6: measuring</summary>

Cold: `docker builder prune -af` then `time docker build --no-cache ...`. Warm: run the same build again straight away and look for `CACHED` on every step. Get sizes with `docker image inspect -f '{{.Size}}' IMAGE` (bytes). Put the numbers in `results.csv`; do not estimate them.
</details>

<details>
<summary>Hint 7: if the size ratio is not under 30 percent</summary>

Check that the final stage really is the chiseled `aspnet` image (`docker history inv:multi`), that you did not copy the whole `/src` folder into it, and that the single-stage image really contains the SDK. Report what you measured even if the ratio is not met, with an explanation; the check will fail honestly.
</details>

<details>
<summary>Hint 8: the history check</summary>

`docker history --no-trunc inv:multi | grep -c "$(tr -d '\n' < feed_token.txt)"` must print `0`. If it prints a non-zero number, search your Dockerfile for the token name in an `ARG`, `ENV` or `COPY`.
</details>
