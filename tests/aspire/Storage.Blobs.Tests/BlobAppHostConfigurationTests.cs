using Aspire.Hosting;
using Aspire.Hosting.ApplicationModel;
using PerlAzureSdk.AspireTesting;
using Shouldly;
using Xunit;

namespace Storage.Blobs.Tests;

public sealed class BlobAppHostConfigurationTests
{
    private const string ProbeKey = "c3ludGhldGljLXByb2JlLWtleQ==";
    private const string ProbeConnectionString =
        "DefaultEndpointsProtocol=https;AccountName=perlsdkliveprobe;AccountKey="
        + ProbeKey + ";EndpointSuffix=core.windows.net";

    [Fact]
    public async Task EmulatorTarget_WithoutLiveSecret_RegistersEmulatorAndCommands()
    {
        await using var scope = CreateAppHostScope(
            ["AzureSdk:Target=emulator", "ConnectionStrings:blobs="]);
        var builder = scope.Builder;

        builder.Resources.ShouldContain(resource => resource.Name == "storage");
        builder.Resources.OfType<ParameterResource>().ShouldBeEmpty();
        var blobs = builder.Resources.Single(resource => resource.Name == "blobs");
        blobs.Annotations.OfType<ResourceCommandAnnotation>()
            .ShouldContain(command => command.Name == "upload-file");
        builder.Resources.ShouldContain(resource => resource.Name == "test-emulator-watcher");
        builder.Resources.ShouldNotContain(resource => resource.Name == "test-05-portal-visual-check");
        builder.Resources.OfType<ExecutableResource>().ShouldAllBe(resource =>
            !resource.Annotations.OfType<CertificateAuthorityCollectionAnnotation>()
                .Any(annotation => annotation.Scope == CertificateTrustScope.None));
    }

    [Fact]
    public async Task LiveTarget_WithConnectionString_RegistersLiveResourcesAndSecret()
    {
        await using var scope = CreateAppHostScope(
            ["AzureSdk:Target=live", $"ConnectionStrings:blobs={ProbeConnectionString}"]);
        var builder = scope.Builder;

        builder.Resources.Select(resource => resource.Name).Order().ShouldBe(
            new[]
            {
                "blobs",
                "test-01-connection-wiring",
                "test-02-blob-crud-and-paging",
                "test-03-blob-sas-auth",
                "test-04-blob-raw-protocol",
                "test-05-portal-visual-check",
            });
        var parameter = builder.Resources.OfType<ParameterResource>().Single();
        parameter.Secret.ShouldBeTrue();
        parameter.IsConnectionString.ShouldBeTrue();
        parameter.Annotations.OfType<ResourceCommandAnnotation>().ShouldBeEmpty();

        (await parameter.GetValueAsync(CancellationToken.None)).ShouldBe(ProbeConnectionString);
    }

    [Fact]
    public async Task LiveTarget_UsesDefaultPerlCertificateTrustForEveryConsumer()
    {
        await using var scope = CreateAppHostScope(
            ["AzureSdk:Target=live", $"ConnectionStrings:blobs={ProbeConnectionString}"]);
        var builder = scope.Builder;

        var consumers = builder.Resources.OfType<ExecutableResource>().ToArray();
        consumers.Length.ShouldBe(5);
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
    public async Task LiveTarget_WithoutSecret_RegistersDescriptiveUnresolvedConnectionString(string missingValue)
    {
        await using var scope = CreateAppHostScope(
            ["AzureSdk:Target=live", $"ConnectionStrings:blobs={missingValue}"]);
        var builder = scope.Builder;

        var parameter = builder.Resources.OfType<ParameterResource>().Single();
        parameter.Name.ShouldBe("blobs");
        parameter.Secret.ShouldBeTrue();
        parameter.IsConnectionString.ShouldBeTrue();

        var input = parameter.Annotations.OfType<InputGeneratorAnnotation>().Single()
            .InputGenerator(parameter);
        input.Name.ShouldBe("blobs");
        input.Label.ShouldBe("Azure Storage account connection string (Shared Key)");
        input.InputType.ShouldBe(InputType.SecretText);
        input.Required.ShouldBeTrue();
        input.Description.ShouldNotBeNull();
        input.Description.ShouldContain("Access keys > key1 or key2 > Connection string");
        input.Description.ShouldContain("AccountName and AccountKey");
        input.Description.ShouldContain("Do not enter a key alone, a Blob URL, or a SAS token/connection string.");
        input.Placeholder.ShouldNotBeNull();
        input.Placeholder.ShouldContain("AccountName=perlsdklive");
        input.Placeholder.ShouldContain("AccountKey=");

        await Should.ThrowAsync<MissingParameterValueException>(async () =>
        {
            await parameter.GetValueAsync(CancellationToken.None);
        });
    }

    [Fact]
    public async Task LiveTarget_LateConnectionString_ValidatesAndInjectsIntoEveryConsumer()
    {
        await using var scope = CreateAppHostScope(
            ["AzureSdk:Target=live", "ConnectionStrings:blobs="]);
        var builder = scope.Builder;
        builder.Configuration["ConnectionStrings:blobs"] = ProbeConnectionString;
        _ = scope.Build();

        var consumers = builder.Resources.OfType<ExecutableResource>().ToArray();
        consumers.Length.ShouldBe(5);
        foreach (var resource in consumers)
        {
            var configuration = await ExecutionConfigurationBuilder.Create(resource)
                .WithEnvironmentVariablesConfig()
                .BuildAsync(builder.ExecutionContext);

            configuration.Exception.ShouldBeNull();
            configuration.EnvironmentVariables.ToDictionary()["BLOBS_CONNECTIONSTRING"]
                .ShouldBe(ProbeConnectionString);
        }
    }

    [Fact]
    public async Task LiveTarget_LateUnsafeConnectionString_BlocksEveryConsumerWithoutDisclosingValue()
    {
        await using var scope = CreateAppHostScope(
            ["AzureSdk:Target=live", "ConnectionStrings:blobs="]);
        var builder = scope.Builder;
        builder.Configuration["ConnectionStrings:blobs"] = "AccountName=production;AccountKey=" + ProbeKey;
        _ = scope.Build();

        var consumers = builder.Resources.OfType<ExecutableResource>().ToArray();
        consumers.Length.ShouldBe(5);
        foreach (var resource in consumers)
        {
            var error = await Should.ThrowAsync<InvalidOperationException>(async () =>
            {
                await ExecutionConfigurationBuilder.Create(resource)
                    .WithEnvironmentVariablesConfig()
                    .BuildAsync(builder.ExecutionContext);
            });

            error.Message.ShouldContain("perlsdklive");
            error.ToString().ShouldNotContain(ProbeKey);
        }
    }

    [Theory]
    [InlineData("AccountName=production;AccountKey=" + ProbeKey)]
    [InlineData("AccountName=perlsdkliveprobe;SharedAccessSignature=sig=synthetic")]
    [InlineData("AccountName=perlsdkliveprobe;AccountKey=" + ProbeKey + ";DefaultEndpointsProtocol=http")]
    [InlineData("AccountName=perlsdkliveprobe;AccountKey=" + ProbeKey + ";BlobEndpoint=https://production.blob.core.windows.net")]
    [InlineData("AccountName=perlsdkliveprobe;AccountKey=" + ProbeKey + ";EndpointSuffix=example.invalid")]
    [InlineData("not-a-connection-string")]
    public void LiveTarget_UnsafeConnectionString_RejectsWithoutDisclosingValue(string connectionString)
    {
        var error = Should.Throw<InvalidOperationException>(() =>
        {
            _ = Program.CreateBuilder(
                ["AzureSdk:Target=live", $"ConnectionStrings:blobs={connectionString}"],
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
