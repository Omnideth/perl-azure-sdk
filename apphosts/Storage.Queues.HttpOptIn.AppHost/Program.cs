using PerlAzureSdk.AppHost.Commands;

namespace Storage.Queues.HttpOptIn.AppHost;

internal static class Program
{
    private static void Main(string[] args)
    {
        var builder = DistributedApplication.CreateBuilder(args);

        var storage = builder.AddAzureStorage("storage").RunAsEmulator();
        var queues = storage.AddQueues("queues");

        builder.AddStorageHttpOptInCases(
            queues,
            StorageHttpOptInService.Queues,
            "../../tests/integration/storage/http-opt-in/queues");

        builder.Build().Run();
    }
}
