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

    [Fact]
    public async Task RunResourceExpectingFailureAsync_FailingPerlTest_ReturnsNonZeroExitAndRedactedOutput()
    {
        var result = await fixture.RunResourceExpectingFailureAsync("perl-test-failure");

        output.WriteLine(result.Output);
        result.ResourceName.ShouldBe("perl-test-failure");
        result.State.ShouldBe(KnownResourceStates.Finished);
        result.ExitCode.ShouldNotBe(0);
        result.Output.ShouldContain("fixture fails intentionally");
        result.Output.ShouldContain("AccountKey=[REDACTED]");
        result.Output.ShouldNotContain("fixture-secret");
    }

    [Fact]
    public async Task RunResourceExpectingFailureAsync_PassingPerlTest_ThrowsUnexpectedSuccess()
    {
        var exception = await Should.ThrowAsync<PerlResourceExecutionException>(
            fixture.RunResourceExpectingFailureAsync("perl-test-success"));

        output.WriteLine(exception.ResourceOutput);
        exception.ResourceName.ShouldBe("perl-test-success");
        exception.State.ShouldBe(KnownResourceStates.Finished);
        exception.ExitCode.ShouldBe(0);
        exception.Message.ShouldContain("Expected Perl resource 'perl-test-success' to fail");
    }
}