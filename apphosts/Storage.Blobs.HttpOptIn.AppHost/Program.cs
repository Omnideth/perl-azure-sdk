using PerlAzureSdk.AppHost.Commands;

namespace Storage.Blobs.HttpOptIn.AppHost;

internal static class Program
{
    private static void Main(string[] args)
    {
        var builder = DistributedApplication.CreateBuilder(args);

        var storage = builder.AddAzureStorage("storage").RunAsEmulator();
        var blobs = storage.AddBlobs("blobs");

        builder.AddStorageHttpOptInCases(
            blobs,
            StorageHttpOptInService.Blobs,
            "../../tests/integration/storage/http-opt-in/blobs");

        builder.Build().Run();
    }
}
