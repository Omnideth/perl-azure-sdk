using Aspire.Hosting.ApplicationModel;
using PerlAzureSdk.AppHost.Commands;

var builder = CreateBuilder(args);
builder.Build().Run();

/// <summary>
/// Configures the Blob Storage Aspire AppHost.
/// </summary>
public partial class Program
{
    private const string IntegrationTestMarker = "ASPIRE_INTEGRATION_TESTS";

    /// <summary>
    /// Creates and configures the Blob Storage AppHost builder without starting the host.
    /// </summary>
    /// <param name="args">Command-line arguments passed to the AppHost.</param>
    /// <param name="disableDashboard">Disables the Aspire dashboard when testing configuration in-process.</param>
    /// <returns>The configured <see cref="IDistributedApplicationBuilder"/>.</returns>
    public static IDistributedApplicationBuilder CreateBuilder(
        string[] args,
        bool disableDashboard = false)
    {
        ArgumentNullException.ThrowIfNull(args);

        var builder = DistributedApplication.CreateBuilder(new DistributedApplicationOptions
        {
            Args = args,
            AssemblyName = typeof(Program).Assembly.FullName,
            DisableDashboard = disableDashboard,
        });

        try
        {
            var repositoryDirectory = Path.GetFullPath(Path.Combine(builder.AppHostDirectory, "..", ".."));
            var target = builder.Configuration["AzureSdk:Target"] ?? "emulator";
            if (target is not ("emulator" or "live"))
            {
                throw new InvalidOperationException("AzureSdk:Target must be 'emulator' or 'live'.");
            }

            IResourceBuilder<IResourceWithConnectionString> blobs;
            if (target == "live")
            {
                blobs = builder.AddLiveStorageConnectionString<Program>(args, "blobs");
            }
            else
            {
                var storage = builder.AddAzureStorage("storage").RunAsEmulator();
                var emulatorBlobs = storage.AddBlobs("blobs");
                emulatorBlobs.WithUploadFileCommand(repositoryDirectory);
                blobs = emulatorBlobs;
            }

            if (target == "emulator")
            {
                builder.AddPerlScript(
                    "tool-blob-watcher",
                    "../scripts",
                    "blob-watcher.pl")
                    .WithReference(blobs)
                    .WaitFor(blobs)
                    .WithExplicitStart()
                    .WithEnvironment("AZURE_SDK_BLOB_ENDPOINT_IDENTITY", "aspire-resource:blobs");

                builder.AddPerlScript(
                    "example-blob-workflow",
                    "../../examples",
                    "blob-upload-list-download.pl")
                    .WithReference(blobs)
                    .WaitFor(blobs)
                    .WithExplicitStart();

                builder.AddPerlScript(
                    "test-emulator-watcher",
                    "../../tests/integration/workflows",
                    "emulator-blob-watcher.t")
                    .WithReference(blobs)
                    .WaitFor(blobs)
                    .WithExplicitStart()
                    .WithEnvironment(IntegrationTestMarker, "1");

                builder.AddPerlScript(
                    "test-emulator-manual-reader",
                    "../../tests/integration/workflows",
                    "emulator-blob-manual-reader.t")
                    .WithReference(blobs)
                    .WaitFor(blobs)
                    .WithExplicitStart()
                    .WithEnvironment(IntegrationTestMarker, "1");

                builder.AddPerlScript(
                    "test-emulator-blob-http-opt-in",
                    "../../tests/integration/storage",
                    "blob-http-opt-in.t")
                    .WithReference(blobs)
                    .WaitFor(blobs)
                    .WithExplicitStart()
                    .WithEnvironment("AZURE_SDK_TEST_MODE", target)
                    .WithEnvironment(IntegrationTestMarker, "1");
            }

            builder.AddPerlScript(
                "test-01-connection-wiring",
                "../../tests/integration/apphost",
                "connection-wiring.t")
                .WithReference(blobs)
                .WaitFor(blobs)
                .WithExplicitStart()
                .WithEnvironment("AZURE_SDK_TEST_MODE", target)
                .WithEnvironment("AZURE_SDK_TEST_SUITE", "integration")
                .WithEnvironment("AZURE_SDK_BLOB_SEED_FILE", "../../data/seed/blob/alpha-blob.txt")
                .WithEnvironment(IntegrationTestMarker, "1");

            builder.AddPerlScript(
                "test-02-blob-crud-and-paging",
                "../../tests/integration/storage",
                "blob-crud-and-paging.t")
                .WithReference(blobs)
                .WaitFor(blobs)
                .WithExplicitStart()
                .WithEnvironment("AZURE_SDK_TEST_MODE", target)
                .WithEnvironment(IntegrationTestMarker, "1");

            builder.AddPerlScript(
                "test-03-blob-sas-auth",
                "../../tests/integration/storage",
                "blob-sas-auth.t")
                .WithReference(blobs)
                .WaitFor(blobs)
                .WithExplicitStart()
                .WithEnvironment("AZURE_SDK_TEST_MODE", target)
                .WithEnvironment(IntegrationTestMarker, "1");

            builder.AddPerlScript(
                "test-04-blob-raw-protocol",
                "../scripts",
                "blob-raw-protocol.pl")
                .WithReference(blobs)
                .WaitFor(blobs)
                .WithExplicitStart()
                .WithEnvironment("AZURE_SDK_TEST_MODE", target);

            if (target == "live")
            {
                builder.AddPerlScript(
                    "test-05-portal-visual-check",
                    "../scripts",
                    "blob-uploader.pl")
                    .WithReference(blobs)
                    .WaitFor(blobs)
                    .WithExplicitStart()
                    .WithEnvironment("AZURE_SDK_TEST_MODE", target)
                    .WithArgs(
                        "--",
                        "--data-root", Path.Combine(repositoryDirectory, "data"),
                        "--file", Path.Combine("seed", "blob", "alpha-blob.txt"),
                        "--container", $"perl-sdk-visual-{Guid.NewGuid():N}",
                        "--blob", "alpha-blob.txt",
                        "--no-overwrite");

                builder.ConfigureLiveStorageConsumers(blobs);
            }

            return builder;
        }
        catch
        {
            // Release configuration FileSystemWatchers when validation rejects the AppHost setup.
            try
            {
                builder.Build().Dispose();
            }
            catch
            {
                // Preserve the original validation failure.
            }

            throw;
        }
    }
}
