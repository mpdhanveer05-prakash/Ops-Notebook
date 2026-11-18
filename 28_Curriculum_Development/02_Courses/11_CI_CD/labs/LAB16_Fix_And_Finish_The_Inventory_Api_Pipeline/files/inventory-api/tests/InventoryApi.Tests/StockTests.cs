using InventoryApi;

namespace InventoryApi.Tests;

public class StockTests
{
    [Fact]
    public void Available_SubtractsReserved() => Assert.Equal(100, Stock.Available(120, 20));

    [Fact]
    public void Available_NeverNegative() => Assert.Equal(0, Stock.Available(5, 9));

    [Fact]
    public void Available_RejectsNegativeInput() =>
        Assert.Throws<ArgumentOutOfRangeException>(() => Stock.Available(-1, 0));

    [Theory]
    [InlineData(100, 20, 80, true)]
    [InlineData(100, 20, 81, false)]
    [InlineData(100, 20, 0, false)]
    public void CanFulfil_RespectsAvailability(int onHand, int reserved, int requested, bool expected) =>
        Assert.Equal(expected, Stock.CanFulfil(onHand, reserved, requested));
}
