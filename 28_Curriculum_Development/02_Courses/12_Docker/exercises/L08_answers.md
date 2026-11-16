# C12-L08 Layer caching and multi-stage builds for a .NET API: knowledge check answers

1. **b.** `COPY . .` includes the changed file, so its checksum changes and the step misses the cache; every later step has a new parent and also misses, so `dotnet restore` runs again. (a) would be true only if the project file was copied alone first. (d) `--no-restore` is a `dotnet publish` option and is unrelated to the cache.

2. **b.** Only the last stage, or the stage named by `--target`, becomes the image. Anything needed from an earlier stage must be copied with `COPY --from=NAME`. Stages may use different bases, and `--from` can name any earlier stage (or an external image).

3. A `RUN` step's cache key is its command text and its parent step. The cache cannot see what the command downloads, so as long as the text and parent are unchanged, the old result is reused even if new package versions exist. Handle it by rebuilding with `--no-cache` when you want fresh packages, by changing the text (for example pinning exact versions), or by combining update and install in one `RUN` so they are never cached separately.

4. `ARG` values are recorded in the image build history (visible with `docker history --no-trunc`) and in the cache metadata of the steps that use them, so anyone who can pull the image can read the token even though the running container does not have it as an environment variable. Use a secret mount (`RUN --mount=type=secret`), which is not stored in any layer or in the history.

5. The chiseled image has no `curl` (and no shell), so the health command fails and the container is reported unhealthy even though the service is fine. Fix: use a command that exists in the image, for example make the application support a `--healthcheck` argument and use `HEALTHCHECK CMD ["dotnet", "InventoryApi.dll", "--healthcheck"]` (exec form), or define the health check outside the image (Compose `healthcheck`, orchestrator probe) with an HTTP probe that does not run inside the container.

6. Cached: the base image pull (nothing changed), `COPY InventoryApi.csproj ./` (project file unchanged) and `RUN dotnet restore` (parent and inputs unchanged). Not cached: `COPY . .` (the checksum of `Program.cs` changed, even though it was only a comment) and therefore `RUN dotnet publish`. The final stage's `COPY --from=build` also re-runs. A comment-only change still changes the file content, so BuildKit treats it as changed.

7. 30 percent of 1,000 MB is 300 MB. 280 MB is under 300 MB, so it meets the criterion (28 percent). The maximum size to meet it would be just under 300 MB. This is a worked example with invented round numbers; the lab asks for your measured sizes.

8. Cache mounts live in the builder's local cache storage, and a fresh runner starts with an empty cache, so the first restore on each runner downloads everything. Improve it by exporting and importing the cache (for example `--cache-to` and `--cache-from` with a registry or local directory, covered in L09), or by using a persistent or shared builder or runner cache.

9. `docker build --target test --secret id=feed_token,src=./feed_token.txt -t inv:test .` (add `-f Dockerfile` if the file has another name). `--target test` stops at the stage named `test`, and the secret is available to any step in the stages that are built that mount it.
