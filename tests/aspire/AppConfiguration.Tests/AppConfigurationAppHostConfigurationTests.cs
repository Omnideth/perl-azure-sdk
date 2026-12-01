using Aspire.Hosting;
using Aspire.Hosting.ApplicationModel;
using PerlAzureSdk.AspireTesting;
using Shouldly;
using Xunit;

namespace AppConfiguration.Tests;

public sealed class AppConfigurationAppHostConfigurationTests
{
    private const string ProbeId = "synthetic-probe-id";
    private const string ProbeSecret = "c3ludGhldGljLXByb2JlLWtleQ==";
    private const string ProbeConnectionString =
        "Endpoint=https://perlsdkliveconfig.azconfig.io;Id=" + ProbeId + ";Secret=" + ProbeSecret;

    [Fact]
    public async Task EmulatorTarget_WithoutLiveSecret_PreservesEmulatorAndTools()
    {
        await using var scope = CreateAppHostScope(
            ["AzureSdk:Target=emulator", "ConnectionStrings:configuration="]);
        var builder = scope.Builder;

        builder.Resources.OfType<ParameterResource>().ShouldBeEmpty();
        builder.Resources.ShouldContain(resource => resource.Name == "configuration");
        builder.Resources.ShouldContain(resource => resource.Name == "tool-config-protocol-capture");
        builder.Resources.ShouldContain(resource => resource.Name == "example-config-crud");
        builder.Resources.ShouldNotContain(resource => resource.Name == "test-03-portal-visual-check");
        builder.Resources.OfType<ExecutableResource>().ShouldAllBe(resource =>
            !resource.Annotations.OfType<CertificateAuthorityCollectionAnnotation>()
                .Any(annotation => annotation.Scope == CertificateTrustScope.None));
    }

    [Theory]
    [InlineData("")]
    [InlineData("   ")]
    public async Task LiveTarget_WithoutSecret_RegistersExactUnresolvedPrompt(string value)
    {
        await using var scope = CreateAppHostScope(
            ["AzureSdk:Target=live", $"ConnectionStrings:configuration={value}"]);
        var builder = scope.Builder;

        var parameter = builder.Resources.OfType<ParameterResource>().Single();
        parameter.Name.ShouldBe("configuration");
        parameter.Secret.ShouldBeTrue();
        parameter.IsConnectionString.ShouldBeTrue();
        var input = parameter.Annotations.OfType<InputGeneratorAnnotation>().Single()
            .InputGenerator(parameter);
        input.Label.ShouldBe("Azure App Configuration connection string (read-write access key)");
        input.InputType.ShouldBe(InputType.SecretText);
        input.Required.ShouldBeTrue();
        input.Description.ShouldNotBeNull();
        input.Description.ShouldContain("Settings > Access settings > Read-write keys tab > Connection string");
        input.Description.ShouldContain("Endpoint, Id, and Secret");
        input.Description.ShouldContain("Azure Storage connection string");
        input.Placeholder.ShouldNotBeNull();
        input.Placeholder.ShouldContain("Endpoint=https://perlsdklive");

        await Should.ThrowAsync<MissingParameterValueException>(async () =>
        {
            await parameter.GetValueAsync(CancellationToken.None);
        });
    }

    [Fact]
    public async Task LiveTarget_WithConnectionString_RegistersOnlyExplicitLiveConsumers()
    {
        await using var scope = CreateAppHostScope(
            ["AzureSdk:Target=live", $"ConnectionStrings:configuration={ProbeConnectionString}"]);
        var builder = scope.Builder;

        builder.Resources.Select(resource => resource.Name).Order().ShouldBe(new[]
        {
            "configuration",
            "test-01-connection-wiring",
            "test-02-config-crud-and-paging",
            "test-03-portal-visual-check",
        });
        var parameter = builder.Resources.OfType<ParameterResource>().Single();
        (await parameter.GetValueAsync(CancellationToken.None)).ShouldBe(ProbeConnectionString);
        var consumers = builder.Resources.OfType<ExecutableResource>().ToArray();
        consumers.Length.ShouldBe(3);
        foreach (var resource in consumers)
        {
            resource.Annotations.OfType<ExplicitStartupAnnotation>().ShouldNotBeEmpty();
            resource.Annotations.OfType<CertificateAuthorityCollectionAnnotation>()
                .Last(annotation => annotation.Scope is not null).Scope.ShouldBe(CertificateTrustScope.None);
        }
    }

    [Theory]
    [InlineData("")]
    [InlineData(":443/")]
    public async Task LiveTarget_LateConnectionString_ValidatesAndInjectsEveryConsumer(string suffix)
    {
        await using var scope = CreateAppHostScope(
            ["AzureSdk:Target=live", "ConnectionStrings:configuration="]);
        var builder = scope.Builder;
        var value = ProbeConnectionString.Replace(".azconfig.io;", $".azconfig.io{suffix};");
        builder.Configuration["ConnectionStrings:configuration"] = value;
        _ = scope.Build();

        var consumers = builder.Resources.OfType<ExecutableResource>().ToArray();
        consumers.Length.ShouldBe(3);
        foreach (var resource in consumers)
        {
            var configuration = await ExecutionConfigurationBuilder.Create(resource)
                .WithEnvironmentVariablesConfig().BuildAsync(builder.ExecutionContext);
            configuration.Exception.ShouldBeNull();
            var environment = configuration.EnvironmentVariables.ToDictionary();
            environment["CONFIGURATION_CONNECTIONSTRING"].ShouldBe(value);
            environment["AZURE_SDK_TEST_MODE"].ShouldBe("live");
            environment.ShouldNotContainKey("BLOBS_CONNECTIONSTRING");
            environment.ShouldNotContainKey("QUEUES_CONNECTIONSTRING");
            environment.ShouldNotContainKey("TABLES_CONNECTIONSTRING");
        }
    }

    [Theory]
    [InlineData("https://production.azconfig.io")]
    [InlineData("https://perlsdkliveconfig.azconfig.io.evil.example")]
    public async Task LiveTarget_LateUnsafeEndpoint_BlocksEveryConsumerWithoutDisclosingCredentials(string endpoint)
    {
        await using var scope = CreateAppHostScope(
            ["AzureSdk:Target=live", "ConnectionStrings:configuration="]);
        var builder = scope.Builder;
        var value = $"Endpoint={endpoint};Id={ProbeId};Secret={ProbeSecret}";
        builder.Configuration["ConnectionStrings:configuration"] = value;
        _ = scope.Build();

        var consumers = builder.Resources.OfType<ExecutableResource>().ToArray();
        consumers.Length.ShouldBe(3);
        foreach (var resource in consumers)
        {
            var error = await Should.ThrowAsync<InvalidOperationException>(async () =>
            {
                await ExecutionConfigurationBuilder.Create(resource)
                    .WithEnvironmentVariablesConfig().BuildAsync(builder.ExecutionContext);
            });
            error.Message.ShouldContain("Live App Configuration tests");
            AssertCredentialsRedacted(error, value);
        }
    }

    [Theory]
    [InlineData("AccountName=perlsdklivetest;AccountKey=" + ProbeSecret)]
    [InlineData("Endpoint=http://perlsdkliveconfig.azconfig.io;Id=" + ProbeId + ";Secret=" + ProbeSecret)]
    [InlineData("Endpoint=https://production.azconfig.io;Id=" + ProbeId + ";Secret=" + ProbeSecret)]
    [InlineData("Endpoint=https://perlsdkliveconfig.azconfig.io/path;Id=" + ProbeId + ";Secret=" + ProbeSecret)]
    [InlineData(ProbeConnectionString + ";Endpoint=https://production.azconfig.io")]
    [InlineData("Endpoint=https://perlsdkliveconfig.azconfig.io;Id=" + ProbeId + ";Secret=not-base64")]
    [InlineData("malformed-" + ProbeSecret)]
    public void LiveTarget_UnsafeConnectionString_FailsWithoutDisclosingCredentials(string value)
    {
        var error = Should.Throw<InvalidOperationException>(() =>
        {
            _ = Program.CreateBuilder(
                ["AzureSdk:Target=live", $"ConnectionStrings:configuration={value}"],
                disableDashboard: true);
        });
        AssertCredentialsRedacted(error, value);
    }

    [Fact]
    public void UnknownTarget_FailsBeforeDeclaringResources()
    {
        var error = Should.Throw<InvalidOperationException>(() =>
        {
            _ = Program.CreateBuilder(["AzureSdk:Target=production"], disableDashboard: true);
        });
        error.Message.ShouldBe("AzureSdk:Target must be 'emulator' or 'live'.");
    }

    private static AppHostConfigurationScope CreateAppHostScope(string[] args)
    {
        return new AppHostConfigurationScope(Program.CreateBuilder(args, disableDashboard: true));
    }

    private static void AssertCredentialsRedacted(Exception error, string value)
    {
        error.ToString().ShouldNotContain(value);
        error.ToString().ShouldNotContain(ProbeId);
        error.ToString().ShouldNotContain(ProbeSecret);
    }
}
