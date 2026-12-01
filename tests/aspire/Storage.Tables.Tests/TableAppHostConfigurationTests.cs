using Aspire.Hosting;
using Aspire.Hosting.ApplicationModel;
using PerlAzureSdk.AspireTesting;
using Shouldly;
using Xunit;

namespace Storage.Tables.Tests;

public sealed class TableAppHostConfigurationTests
{
    private const string ProbeKey = "c3ludGhldGljLXByb2JlLWtleQ==";
    private const string ProbeConnectionString =
        "DefaultEndpointsProtocol=https;AccountName=perlsdklivetest;AccountKey="
        + ProbeKey + ";EndpointSuffix=core.windows.net";

    [Fact]
    public async Task EmulatorTarget_WithoutLiveSecret_RegistersEmulatorAndTools()
    {
        await using var scope = CreateAppHostScope(
            ["AzureSdk:Target=emulator", "ConnectionStrings:tables="]);
        var builder = scope.Builder;

        builder.Resources.ShouldContain(resource => resource.Name == "storage");
        builder.Resources.OfType<ParameterResource>().ShouldBeEmpty();
        builder.Resources.ShouldContain(resource => resource.Name == "tables");
        builder.Resources.ShouldContain(resource => resource.Name == "tool-table-protocol-capture");
        builder.Resources.ShouldContain(resource => resource.Name == "example-table-transaction");
        builder.Resources.ShouldNotContain(resource => resource.Name == "test-04-portal-visual-check");
        builder.Resources.OfType<ExecutableResource>().ShouldAllBe(resource =>
            !resource.Annotations.OfType<CertificateAuthorityCollectionAnnotation>()
                .Any(annotation => annotation.Scope == CertificateTrustScope.None));
    }

    [Fact]
    public async Task LiveTarget_WithSharedAccountConnectionString_RegistersLiveResourcesAndSecret()
    {
        await using var scope = CreateAppHostScope(
            ["AzureSdk:Target=live", $"ConnectionStrings:tables={ProbeConnectionString}"]);
        var builder = scope.Builder;

        builder.Resources.Select(resource => resource.Name).Order().ShouldBe(new[]
        {
            "tables",
            "test-01-connection-wiring",
            "test-02-table-crud-and-txns",
            "test-03-table-sas-auth",
            "test-04-portal-visual-check",
        });
        var parameter = builder.Resources.OfType<ParameterResource>().Single();
        parameter.Secret.ShouldBeTrue();
        parameter.IsConnectionString.ShouldBeTrue();
        (await parameter.GetValueAsync(CancellationToken.None)).ShouldBe(ProbeConnectionString);
    }

    [Fact]
    public async Task LiveTarget_AllConsumers_UseNormalPerlTrustAndExplicitStart()
    {
        await using var scope = CreateAppHostScope(
            ["AzureSdk:Target=live", $"ConnectionStrings:tables={ProbeConnectionString}"]);
        var builder = scope.Builder;

        var consumers = builder.Resources.OfType<ExecutableResource>().ToArray();
        consumers.Length.ShouldBe(4);
        foreach (var resource in consumers)
        {
            resource.Annotations.OfType<ExplicitStartupAnnotation>().ShouldNotBeEmpty();
            resource.Annotations.OfType<CertificateAuthorityCollectionAnnotation>()
                .Last(annotation => annotation.Scope is not null).Scope
                .ShouldBe(CertificateTrustScope.None);
        }
    }

    [Theory]
    [InlineData("")]
    [InlineData("   ")]
    public async Task LiveTarget_WithoutSecret_RegistersExactUnresolvedPrompt(string missingValue)
    {
        await using var scope = CreateAppHostScope(
            ["AzureSdk:Target=live", $"ConnectionStrings:tables={missingValue}"]);
        var builder = scope.Builder;

        var parameter = builder.Resources.OfType<ParameterResource>().Single();
        parameter.Name.ShouldBe("tables");
        parameter.Secret.ShouldBeTrue();
        parameter.IsConnectionString.ShouldBeTrue();
        var input = parameter.Annotations.OfType<InputGeneratorAnnotation>().Single()
            .InputGenerator(parameter);
        input.Name.ShouldBe("tables");
        input.Label.ShouldBe("Azure Storage account connection string (Shared Key)");
        input.InputType.ShouldBe(InputType.SecretText);
        input.Required.ShouldBeTrue();
        input.Description.ShouldNotBeNull();
        input.Description.ShouldContain("Access keys > key1 or key2 > Connection string");
        input.Description.ShouldContain("AccountName and AccountKey");
        input.Description.ShouldContain("Do not enter a key alone, a Table URL, or a SAS token/connection string.");
        input.Placeholder.ShouldNotBeNull();
        input.Placeholder.ShouldContain("AccountName=perlsdklive");
        input.Placeholder.ShouldContain("AccountKey=");

        await Should.ThrowAsync<MissingParameterValueException>(async () =>
        {
            await parameter.GetValueAsync(CancellationToken.None);
        });
    }

    [Theory]
    [InlineData("")]
    [InlineData(";TableEndpoint=https://perlsdklivetest.table.core.windows.net/")]
    public async Task LiveTarget_LateConnectionString_InjectsExpectedEnvironmentIntoEveryConsumer(string endpoint)
    {
        await using var scope = CreateAppHostScope(
            ["AzureSdk:Target=live", "ConnectionStrings:tables="]);
        var builder = scope.Builder;
        var connectionString = ProbeConnectionString + endpoint;
        builder.Configuration["ConnectionStrings:tables"] = connectionString;
        _ = scope.Build();

        var consumers = builder.Resources.OfType<ExecutableResource>().ToArray();
        consumers.Length.ShouldBe(4);
        foreach (var resource in consumers)
        {
            var configuration = await ExecutionConfigurationBuilder.Create(resource)
                .WithEnvironmentVariablesConfig()
                .BuildAsync(builder.ExecutionContext);

            configuration.Exception.ShouldBeNull();
            var environment = configuration.EnvironmentVariables.ToDictionary();
            environment["TABLES_CONNECTIONSTRING"].ShouldBe(connectionString);
            environment["AZURE_SDK_TEST_MODE"].ShouldBe("live");
            environment.ShouldNotContainKey("BLOBS_CONNECTIONSTRING");
            environment.ShouldNotContainKey("QUEUES_CONNECTIONSTRING");
        }
    }

    [Theory]
    [InlineData("AccountName=production;AccountKey=" + ProbeKey)]
    [InlineData(ProbeConnectionString + ";TableEndpoint=https://production.table.core.windows.net")]
    public async Task LiveTarget_LateUnsafeConnectionString_BlocksEveryConsumerWithoutDisclosingValue(
        string connectionString)
    {
        await using var scope = CreateAppHostScope(
            ["AzureSdk:Target=live", "ConnectionStrings:tables="]);
        var builder = scope.Builder;
        builder.Configuration["ConnectionStrings:tables"] = connectionString;
        _ = scope.Build();

        var consumers = builder.Resources.OfType<ExecutableResource>().ToArray();
        consumers.Length.ShouldBe(4);
        foreach (var resource in consumers)
        {
            var error = await Should.ThrowAsync<InvalidOperationException>(async () =>
            {
                await ExecutionConfigurationBuilder.Create(resource)
                    .WithEnvironmentVariablesConfig()
                    .BuildAsync(builder.ExecutionContext);
            });

            error.Message.ShouldContain("Live Table tests");
            error.ToString().ShouldNotContain(ProbeKey);
            error.ToString().ShouldNotContain(connectionString);
        }
    }

    [Theory]
    [InlineData("AccountName=production;AccountKey=" + ProbeKey)]
    [InlineData("AccountName=perlsdklivetest;SharedAccessSignature=sig=synthetic")]
    [InlineData("AccountName=perlsdklivetest")]
    [InlineData("UseDevelopmentStorage=true")]
    [InlineData(ProbeConnectionString + ";TableEndpoint=http://perlsdklivetest.table.core.windows.net")]
    [InlineData("AccountName=perlsdklivetest;AccountKey=" + ProbeKey + ";DefaultEndpointsProtocol=http")]
    [InlineData("AccountName=perlsdklivetest;AccountKey=" + ProbeKey + ";EndpointSuffix=example.invalid")]
    [InlineData("not-a-connection-string")]
    public void LiveTarget_UnsafeConnectionString_RejectsWithoutDisclosingValue(string connectionString)
    {
        var error = Should.Throw<InvalidOperationException>(() =>
        {
            _ = Program.CreateBuilder(
                ["AzureSdk:Target=live", $"ConnectionStrings:tables={connectionString}"],
                disableDashboard: true);
        });

        error.Message.ShouldNotContain(connectionString);
        error.ToString().ShouldNotContain(ProbeKey);
        error.ToString().ShouldNotContain("sig=synthetic");
    }

    [Fact]
    public void UnknownTarget_FailsWithoutFallingBackToEmulator()
    {
        var error = Should.Throw<InvalidOperationException>(() =>
        {
            _ = Program.CreateBuilder(["AzureSdk:Target=invalid"], disableDashboard: true);
        });

        error.Message.ShouldBe("AzureSdk:Target must be 'emulator' or 'live'.");
    }

    private static AppHostConfigurationScope CreateAppHostScope(string[] args)
    {
        return new AppHostConfigurationScope(Program.CreateBuilder(args, disableDashboard: true));
    }
}
