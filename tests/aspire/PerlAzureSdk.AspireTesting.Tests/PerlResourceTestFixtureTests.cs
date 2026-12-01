using Aspire.Hosting.ApplicationModel;
using Shouldly;
using Xunit;
using Xunit.Abstractions;

namespace PerlAzureSdk.AspireTesting.Tests;

public sealed class PerlResourceTestFixtureTests(
    TestingAppFixture fixture,
    ITestOutputHelper output) : IClassFixture<TestingAppFixture>
{
    [Fact]
    public async Task RunResourceAsync_PassingPerlTest_ReturnsTapOutput()
    {
        var resourceOutput = await fixture.RunResourceAsync("perl-test-success");

        output.WriteLine(fixture.GetAppHostOutput());
        output.WriteLine(resourceOutput);
        resourceOutput.ShouldContain("fixture succeeds");
    }

    [Fact]
    public async Task RunResourceAsync_FailingPerlTest_ReportsFailureWithoutCredential()
    {
        var exception = await Should.ThrowAsync<PerlResourceExecutionException>(
            fixture.RunResourceAsync("perl-test-failure"));

        output.WriteLine(exception.ResourceOutput);
        exception.ResourceName.ShouldBe("perl-test-failure");
        exception.State.ShouldBe(KnownResourceStates.Finished);
        exception.ExitCode.ShouldNotBe(0);
        exception.ResourceOutput.ShouldContain("fixture fails intentionally");
        exception.ResourceOutput.ShouldContain("AccountKey=[REDACTED]");
        exception.ResourceOutput.ShouldNotContain("fixture-secret");
    }
}