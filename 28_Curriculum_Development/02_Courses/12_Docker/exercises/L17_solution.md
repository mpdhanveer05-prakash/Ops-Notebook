# C12-L17 Shrink the Brewbase images and prove it: reference solution and marking notes

`labs/LAB17_Shrink_The_Brewbase_Images_And_Prove_It/solution.sh` builds and measures the reference variants and writes a model report. This solution deliberately contains **no measured numbers**: the lab has not been run against a container engine yet, and sizes, CVE counts and times depend on the machine and the date. Marking is therefore about method and evidence, not about matching figures.

## Reference variants

```dockerfile
# Dockerfile.slim            Dockerfile.alpine           Dockerfile.distroless
FROM node:22-slim            FROM node:22-alpine         FROM gcr.io/distroless/nodejs22-debian12:nonroot
WORKDIR /app                 WORKDIR /app                WORKDIR /app
COPY package.json server.js ./  (same)                   COPY package.json server.js ./
USER node                    USER node                   EXPOSE 3000
EXPOSE 3000                  EXPOSE 3000                 CMD ["server.js"]
CMD ["node", "server.js"]    CMD ["node", "server.js"]
```

Expected qualitative result: all three are far smaller than the baseline, mainly because the baseline carries a full Debian userland and copies the whole folder; distroless and Alpine tend to be the smallest and have the fewest scanner findings; slim keeps a shell. If your own measurements disagree, report your measurements.

## What a good report says

- Recommendation with the reason tied to evidence from the table (size, CVE counts if available, start time).
- The trade-off in terms the on-call engineer cares about: shell or no shell, glibc or musl, who patches the base.
- One rejected alternative and the specific fact that rejected it (for example Alpine: the native-module risk has not been tested; distroless: the team has no debug procedure yet).
- The limits of the measurement: single machine, number of repetitions, whether the network or a cache was involved, the date, tool versions; uncompressed versus compressed size.

## Marking notes (20 points)

- 6 points: `results.csv` contains measured rows for baseline and three variants, each health `ok`, and `check.sh` agrees with the recorded sizes.
- 3 points: at least one variant is 50 percent or more smaller (by measurement).
- 7 points: the report: recommendation with evidence (3), trade-offs including debuggability and compatibility (3), limits of measurement (1).
- 2 points: only one base change per variant, `COPY` of named files, non-root user.
- 2 points: stretch (`inventory-api` Dockerfile with a chiseled runtime and a reasoned expectation) or, instead, `dive` output discussed in the report.

Common deductions: quoting local and compressed sizes interchangeably; a recommendation that rests on size alone; a CVE comparison of scans taken on different days; a result with a failing health check; changing the base image **and** the `COPY` in a single step so the effect cannot be attributed.

## The .NET stretch (model answer)

```dockerfile
FROM mcr.microsoft.com/dotnet/sdk:<major>.0 AS build
WORKDIR /src
COPY *.csproj ./
RUN dotnet restore
COPY . .
RUN dotnet publish -c Release -o /out --no-restore

FROM mcr.microsoft.com/dotnet/aspnet:<major>.0-noble-chiseled
WORKDIR /app
COPY --from=build /out .
EXPOSE 8080
ENTRYPOINT ["dotnet", "InventoryApi.dll"]
```

Replace `<major>` with the .NET major version you use and confirm the tag exists on Microsoft's page. Expected differences: the final image contains no SDK and, with the chiseled tag, no shell or package manager; the runtime image is non-root by default, and the application listens on a port above 1024. Debugging needs an ephemeral container.
