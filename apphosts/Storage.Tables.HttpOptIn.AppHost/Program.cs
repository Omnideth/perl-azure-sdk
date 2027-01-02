using PerlAzureSdk.AppHost.Commands;

namespace Storage.Tables.HttpOptIn.AppHost;

internal static class Program
{
    private static void Main(string[] args)
    {
        var builder = DistributedApplication.CreateBuilder(args);

        var storage = builder.AddAzureStorage("storage").RunAsEmulator();
        var tables = storage.AddTables("tables");

        builder.AddStorageHttpOptInCases(
            tables,
            StorageHttpOptInService.Tables,
            "../../tests/integration/storage/http-opt-in/tables");

        builder.Build().Run();
    }
}
