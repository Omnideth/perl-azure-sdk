using Shouldly;
using Xunit;

namespace PerlAzureSdk.AspireTesting.Tests;

public sealed class PerlResourceFixtureLifecycleTests
{
    [Fact]
    public async Task DisposeAsync_InitializedFixture_PreventsFurtherExecution()
    {
        var fixture = new TestingAppFixture();
        try
        {
            await fixture.InitializeAsync();
            await fixture.DisposeAsync();

            await Should.ThrowAsync<InvalidOperationException>(
                fixture.RunResourceAsync("perl-test-success"));
        }
        finally
        {
            await fixture.DisposeAsync();
        }
    }
}