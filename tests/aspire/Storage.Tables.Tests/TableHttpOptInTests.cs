using Shouldly;
using Xunit;
using Xunit.Abstractions;

namespace Storage.Tables.Tests;

/// <summary>
/// Verifies per-behavior Table Storage non-loopback HTTP opt-in enforcement against Azurite.
/// </summary>
public sealed class TableHttpOptInTests(
    TableHttpOptInAppFixture fixture,
    ITestOutputHelper output) : IClassFixture<TableHttpOptInAppFixture>
{
    [Theory]
    [Trait("Category", "Integration")]
    [InlineData(
        "http-opt-in-reject-derived-http",
        "Table endpoint must use HTTPS outside loopback (pass allow_http_endpoint for a non-loopback HTTP emulator)")]
    [InlineData(
        "http-opt-in-reject-unopted-non-loopback",
        "Table endpoint must use HTTPS outside loopback (pass allow_http_endpoint for a non-loopback HTTP emulator)")]
    [InlineData(
        "http-opt-in-reject-mismatch-path",
        "Table endpoint must use HTTPS outside loopback unless it matches allow_http_endpoint")]
    [InlineData(
        "http-opt-in-reject-mismatch-port",
        "Table endpoint must use HTTPS outside loopback unless it matches allow_http_endpoint")]
    [InlineData(
        "http-opt-in-reject-mismatch-host",
        "Table endpoint must use HTTPS outside loopback unless it matches allow_http_endpoint")]
    [InlineData(
        "http-opt-in-reject-malformed-https-scheme",
        "allow_http_endpoint must be an absolute http URI with a host")]
    [InlineData(
        "http-opt-in-reject-malformed-userinfo",
        "allow_http_endpoint must be an absolute http URI with a host")]
    [InlineData(
        "http-opt-in-reject-malformed-query",
        "allow_http_endpoint must be an absolute http URI with a host")]
    [InlineData(
        "http-opt-in-reject-sas-opt-in",
        "allow_http_endpoint is only supported for Shared Key connection strings")]
    public async Task AllowHttpEndpoint_DisallowedConfiguration_ExitsWithExpectedErrorAndRedactedOutput(
        string resourceName,
        string expectedError)
    {
        var result = await fixture.RunResourceExpectingFailureAsync(resourceName);

        output.WriteLine(result.Output);

        result.ExitCode.ShouldNotBe(0);
        result.Output.ShouldContain(expectedError);
        result.Output.ShouldNotContain("UNEXPECTED_SUCCESS");
        await fixture.AssertNoSecretLeakAsync("tables", result.Output);
    }

    [Fact]
    [Trait("Category", "Integration")]
    public async Task AllowHttpEndpoint_MatchingNonLoopbackEndpoint_CompletesRoundTrip()
    {
        var resourceOutput = await fixture.RunResourceAsync("http-opt-in-allow-matching-endpoint-round-trip");

        output.WriteLine(resourceOutput);

        resourceOutput.ShouldContain("table-http-opt-in=ok");
        await fixture.AssertNoSecretLeakAsync("tables", resourceOutput);
    }
}
