using Shouldly;
using Xunit;
using Xunit.Abstractions;

namespace AppConfiguration.Tests;

public sealed class AppConfigurationTests(
    AppConfigurationAppFixture fixture,
    ITestOutputHelper output) : IClassFixture<AppConfigurationAppFixture>
{
    [Fact]
    [Trait("Category", "Integration")]
    public async Task AppConfiguration_AppHostContract_InjectsConnectionString()
    {
        var resourceOutput = await fixture.RunResourceAsync(
            "test-01-connection-wiring");

        output.WriteLine(fixture.GetAppHostOutput());
        output.WriteLine(resourceOutput);
        resourceOutput.ShouldContain("AppHost injects the Configuration connection string");
    }

    [Fact]
    [Trait("Category", "Integration")]
    public async Task AppConfiguration_PerformsConditionalCrudAndPaging_Succeeds()
    {
        var resourceOutput = await fixture.RunResourceAsync(
            "test-02-config-crud-and-paging");

        output.WriteLine(fixture.GetAppHostOutput());
        output.WriteLine(resourceOutput);
    }

    [Fact]
    [Trait("Category", "Integration")]
    public async Task SetValueCommand_ValidValue_ReturnsRedactedResult()
    {
        var key = $"apphost-command:{Guid.NewGuid():N}";
        var value = $"value-{Guid.NewGuid():N}";
        const string Label = "integration";
        var result = await fixture.ExecuteCommandAsync(
            "configuration",
            "set-value",
            new Dictionary<string, string?>
            {
                ["key"] = key,
                ["value"] = value,
                ["label"] = Label,
                ["content-type"] = "text/plain",
            });

        result.Success.ShouldBeTrue(result.Message);
        result.Data.ShouldNotBeNull();
        result.Data.Value.ShouldContain($"key={key}");
        result.Data.Value.ShouldContain($"label={Label}");
        result.Data.Value.ShouldContain("value=<set>");
        result.Data.Value.ShouldContain("etag=<set>");
        AssertNoConfigurationSecrets(result, value);
    }

    [Theory]
    [Trait("Category", "Integration")]
    [InlineData("invalid%key", "value")]
    public async Task SetValueCommand_InvalidKey_ReturnsFailure(string key, string value)
    {
        var result = await fixture.ExecuteCommandAsync(
            "configuration",
            "set-value",
            new Dictionary<string, string?>
            {
                ["key"] = key,
                ["value"] = value,
            });

        result.Success.ShouldBeFalse();
        result.Message.ShouldBe("Command argument validation failed.");
        AssertNoConfigurationSecrets(result, value);
    }

    [Fact]
    [Trait("Category", "Integration")]
    public async Task SetValueCommand_OversizedValue_ReturnsFailure()
    {
        var value = new string('x', (10 * 1024) - 5);
        var result = await fixture.ExecuteCommandAsync(
            "configuration",
            "set-value",
            new Dictionary<string, string?>
            {
                ["key"] = "oversized",
                ["value"] = value,
            });

        result.Success.ShouldBeFalse();
        result.Message.ShouldBe("Command argument validation failed.");
        AssertNoConfigurationSecrets(result, value);
    }

    private static void AssertNoConfigurationSecrets(
        Aspire.Hosting.ApplicationModel.ExecuteCommandResult result,
        string value)
    {
        var commandOutput = string.Join(Environment.NewLine, result.Message, result.Data?.Value);
        commandOutput.ShouldNotContain(value);
        foreach (var secretMarker in new[]
        {
            "Secret",
            "Credential",
            "Signature",
            "Authorization",
            "CONFIGURATION_CONNECTIONSTRING",
            "ConnectionStrings__configuration",
        })
        {
            commandOutput.ShouldNotContain(secretMarker, Case.Insensitive);
        }
    }
}