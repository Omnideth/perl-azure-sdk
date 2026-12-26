using Shouldly;
using Xunit;
using Xunit.Abstractions;

namespace Storage.Blobs.Tests;

public sealed class BlobStorageTests(
    BlobStorageAppFixture fixture,
    ITestOutputHelper output) : IClassFixture<BlobStorageAppFixture>
{
    [Fact]
    [Trait("Category", "Integration")]
    public Task BlobStorage_PerformsCrudAndPaging_Succeeds()
    {
        return RunResourceAsync("test-02-blob-crud-and-paging");
    }

    [Fact]
    [Trait("Category", "Integration")]
    public Task BlobSas_DownloadsWithoutAccountKey_Succeeds()
    {
        return RunResourceAsync("test-03-blob-sas-auth");
    }

    [Fact]
    [Trait("Category", "Integration")]
    public Task AppHostContract_ReceivesExpectedEnvironment_Succeeds()
    {
        return RunResourceAsync("test-01-connection-wiring");
    }

    [Fact]
    [Trait("Category", "Integration")]
    public Task BlobWatcher_ProcessesChangesAndCheckpoints_Succeeds()
    {
        return RunResourceAsync("test-emulator-watcher");
    }

    [Fact]
    [Trait("Category", "Integration")]
    public Task BlobManualReader_DownloadsSeededBlob_Succeeds()
    {
        return RunResourceAsync("test-emulator-manual-reader");
    }

    [Fact]
    [Trait("Category", "Integration")]
    public Task BlobProtocol_AgreesWithAzurite_Succeeds()
    {
        return RunResourceAsync("test-04-blob-raw-protocol");
    }

    [Fact]
    [Trait("Category", "Integration")]
    public Task BlobHttpOptIn_RejectsUnoptedAndMismatched_AndAllowsMatchingEndpoint()
    {
        return RunResourceAsync("test-emulator-blob-http-opt-in");
    }

    [Fact]
    [Trait("Category", "Integration")]
    public async Task UploadFileCommand_ValidFile_ReturnsBoundedRedactedResult()
    {
        var container = $"apphost-command-{Guid.NewGuid():N}";
        var result = await fixture.ExecuteCommandAsync(
            "blobs",
            "upload-file",
            new Dictionary<string, string?>
            {
                ["file"] = "seed/blob/alpha-blob.txt",
                ["container"] = container,
            });

        result.Success.ShouldBeTrue(result.Message);
        result.Data.ShouldNotBeNull();
        result.Data.Value.ShouldContain($"container={container}");
        result.Data.Value.ShouldContain("blob=alpha-blob.txt");
        result.Data.Value.ShouldContain($"bytes={GetSeedFileLength()}");
        AssertNoBlobCredentials(result);
    }

    [Theory]
    [Trait("Category", "Integration")]
    [InlineData("../README.md")]
    [InlineData("seed/blob/missing.txt")]
    public async Task UploadFileCommand_InvalidPath_ReturnsFailure(string file)
    {
        var result = await fixture.ExecuteCommandAsync(
            "blobs",
            "upload-file",
            new Dictionary<string, string?> { ["file"] = file });

        result.Success.ShouldBeFalse();
    result.Message.ShouldBe("Command argument validation failed.");
        AssertNoBlobCredentials(result);
    }

    [Fact]
    [Trait("Category", "Integration")]
    public async Task UploadFileCommand_OversizedPath_ReturnsFailure()
    {
        var result = await fixture.ExecuteCommandAsync(
            "blobs",
            "upload-file",
            new Dictionary<string, string?> { ["file"] = new string('x', 1025) });

        result.Success.ShouldBeFalse();
        result.Message.ShouldBe("Command argument validation failed.");
        AssertNoBlobCredentials(result);
    }

    private async Task RunResourceAsync(string resourceName)
    {
        var resourceOutput = await fixture.RunResourceAsync(resourceName);

        output.WriteLine(fixture.GetAppHostOutput());
        output.WriteLine(resourceOutput);
    }

    private static long GetSeedFileLength()
    {
        var directory = new DirectoryInfo(AppContext.BaseDirectory);
        while (directory is not null)
        {
            var seedFile = Path.Combine(directory.FullName, "data", "seed", "blob", "alpha-blob.txt");
            if (File.Exists(seedFile))
            {
                return new FileInfo(seedFile).Length;
            }

            directory = directory.Parent;
        }

        throw new FileNotFoundException("Unable to locate the Blob command fixture.");
    }

    private static void AssertNoBlobCredentials(Aspire.Hosting.ApplicationModel.ExecuteCommandResult result)
    {
        var output = string.Join(Environment.NewLine, result.Message, result.Data?.Value);
        foreach (var secretMarker in new[]
        {
            "AccountKey",
            "SharedKey",
            "Authorization",
            "BLOBS_CONNECTIONSTRING",
            "ConnectionStrings__blobs",
        })
        {
            output.ShouldNotContain(secretMarker, Case.Insensitive);
        }
    }
}