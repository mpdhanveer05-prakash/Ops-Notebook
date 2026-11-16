// Stand-in for the Brewbase inventory-api used in C12-LAB08 (no NuGet packages beyond the SDK).
// Routes: GET /healthz, GET /stock, POST /reservations
// "--healthcheck" makes the process probe its own /healthz and exit 0 or 1, so the image
// needs no shell, curl or wget (chiseled runtime images have none of them).
if (args.Contains("--healthcheck"))
{
    var port = Environment.GetEnvironmentVariable("ASPNETCORE_HTTP_PORTS") ?? "8080";
    using var http = new HttpClient { Timeout = TimeSpan.FromSeconds(2) };
    try
    {
        var response = await http.GetAsync($"http://127.0.0.1:{port}/healthz");
        return response.IsSuccessStatusCode ? 0 : 1;
    }
    catch
    {
        return 1;
    }
}

var builder = WebApplication.CreateBuilder(args);
var app = builder.Build();

var stock = new Dictionary<string, int> { ["espresso-beans"] = 40, ["oat-milk"] = 12 };

app.MapGet("/healthz", () => Results.Json(new { status = "ok" }));
app.MapGet("/stock", () => Results.Json(stock));
app.MapPost("/reservations", (Reservation r) =>
{
    if (!stock.TryGetValue(r.Sku, out var have) || have < r.Quantity)
    {
        return Results.Conflict(new { error = "insufficient stock" });
    }
    stock[r.Sku] = have - r.Quantity;
    return Results.Created($"/reservations/{r.Sku}", new { r.Sku, r.Quantity });
});

app.Run();
return 0;

record Reservation(string Sku, int Quantity);
