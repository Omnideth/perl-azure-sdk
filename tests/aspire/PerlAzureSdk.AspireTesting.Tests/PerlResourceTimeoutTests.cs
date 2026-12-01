using Shouldly;
using Xunit;
using Xunit.Abstractions;

namespace PerlAzureSdk.AspireTesting.Tests;

public sealed class PerlResourceTimeoutTests(
    TimeoutTestingAppFixture fixture,
    ITestOutputHelper output) : IClassFixture<TimeoutTestingAppFixture>
{
    [Fact]
    public async Task RunResourceAsync_SlowPerlTest_ReportsTimeout()
    {
        var exception = await Should.ThrowAsync<PerlResourceExecutionException>(
            fixture.RunResourceAsync("perl-test-timeout"));

        output.WriteLine(fixture.GetAppHostOutput());
        output.WriteLine(exception.ResourceOutput);
        exception.ResourceName.ShouldBe("perl-test-timeout");
        exception.Message.ShouldContain("exceeded");
        exception.ResourceOutput.ShouldContain("timeout fixture started");
    }
}
