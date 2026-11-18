namespace InventoryApi;

/// <summary>Pure stock rules, kept free of HTTP so they are easy to unit test.</summary>
public static class Stock
{
    public static int Available(int onHand, int reserved)
    {
        if (onHand < 0 || reserved < 0)
        {
            throw new ArgumentOutOfRangeException(nameof(onHand), "Quantities cannot be negative.");
        }

        return Math.Max(0, onHand - reserved);
    }

    public static bool CanFulfil(int onHand, int reserved, int requested) =>
        requested > 0 && requested <= Available(onHand, reserved);
}
