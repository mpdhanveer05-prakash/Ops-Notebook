using InventoryApi;

var builder = WebApplication.CreateBuilder(args);
var app = builder.Build();

var version = Environment.GetEnvironmentVariable("APP_VERSION") ?? "dev";
var stock = new Dictionary<string, (int OnHand, int Reserved)>
{
    ["BEAN-001"] = (120, 20),
    ["BEAN-002"] = (15, 15),
};

app.MapGet("/healthz", () => "ok");
app.MapGet("/version", () => Results.Json(new { version }));
app.MapGet("/stock/{sku}", (string sku) =>
    stock.TryGetValue(sku, out var s)
        ? Results.Json(new { sku, available = Stock.Available(s.OnHand, s.Reserved) })
        : Results.NotFound());

app.Run();

public partial class Program;
