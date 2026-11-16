# syntax=docker/dockerfile:1
# Cross-compiling: the SDK stage always runs on the BUILD machine's architecture.
FROM --platform=$BUILDPLATFORM mcr.microsoft.com/dotnet/sdk:10.0 AS build
ARG TARGETARCH
WORKDIR /src
COPY InventoryApi.csproj ./
RUN --mount=type=cache,target=/root/.nuget/packages \
    dotnet restore -a "$(case "$TARGETARCH" in amd64) echo x64;; *) echo "$TARGETARCH";; esac)"
COPY Program.cs ./
RUN --mount=type=cache,target=/root/.nuget/packages \
    dotnet publish -c Release --no-restore -o /out \
      -a "$(case "$TARGETARCH" in amd64) echo x64;; *) echo "$TARGETARCH";; esac)"

# The runtime stage is pulled for the TARGET architecture automatically.
FROM mcr.microsoft.com/dotnet/aspnet:10.0-noble-chiseled
WORKDIR /app
COPY --from=build /out ./
ENV ASPNETCORE_HTTP_PORTS=5000
EXPOSE 5000
USER $APP_UID
ENTRYPOINT ["dotnet", "InventoryApi.dll"]
