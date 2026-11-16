# syntax=docker/dockerfile:1
# Emulated: the SDK stage runs for the TARGET architecture, so on a different host it runs under QEMU.
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY InventoryApi.csproj ./
RUN --mount=type=cache,target=/root/.nuget/packages dotnet restore
COPY Program.cs ./
RUN --mount=type=cache,target=/root/.nuget/packages dotnet publish -c Release --no-restore -o /out

FROM mcr.microsoft.com/dotnet/aspnet:10.0-noble-chiseled
WORKDIR /app
COPY --from=build /out ./
ENV ASPNETCORE_HTTP_PORTS=5000
EXPOSE 5000
USER $APP_UID
ENTRYPOINT ["dotnet", "InventoryApi.dll"]
