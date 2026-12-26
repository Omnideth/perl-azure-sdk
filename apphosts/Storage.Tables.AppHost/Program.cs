using Aspire.Hosting.ApplicationModel;
using PerlAzureSdk.AppHost.Commands;

var builder = CreateBuilder(args);
builder.Build().Run();

/// <summary>
/// Configures the Table Storage Aspire AppHost.
/// </summary>
public partial class Program
{
    private const string IntegrationTestMarker = "ASPIRE_INTEGRATION_TESTS";

    /// <summary>
    /// Creates and configures the Table Storage AppHost builder without starting the host.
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
            var target = builder.Configuration["AzureSdk:Target"] ?? "emulator";
            if (target is not ("emulator" or "live"))
            {
                throw new InvalidOperationException("AzureSdk:Target must be 'emulator' or 'live'.");
            }

            IResourceBuilder<IResourceWithConnectionString> tables;
            if (target == "live")
            {
                tables = builder.AddLiveStorageConnectionString<Program>(args, "tables");
            }
            else
            {
                var storage = builder.AddAzureStorage("storage").RunAsEmulator();
                tables = storage.AddTables("tables");
            }

            builder.AddPerlScript(
                "test-01-connection-wiring",
                "../../tests/integration/apphost",
                "connection-wiring.t")
                .WithReference(tables)
                .WaitFor(tables)
                .WithExplicitStart()
                .WithEnvironment("AZURE_SDK_TEST_SERVICE", "table")
                .WithEnvironment("AZURE_SDK_TEST_MODE", target)
                .WithEnvironment("AZURE_SDK_TEST_SUITE", "integration")
                .WithEnvironment(IntegrationTestMarker, "1");

            builder.AddPerlScript(
                "test-02-table-crud-and-txns",
                "../../tests/integration/storage",
                "table-crud-and-txns.t")
                .WithReference(tables)
                .WaitFor(tables)
                .WithExplicitStart()
                .WithEnvironment("AZURE_SDK_TEST_MODE", target)
                .WithEnvironment(IntegrationTestMarker, "1");

            builder.AddPerlScript(
                "test-03-table-sas-auth",
                "../../tests/integration/storage",
                "table-sas-auth.t")
                .WithReference(tables)
                .WaitFor(tables)
                .WithExplicitStart()
                .WithEnvironment("AZURE_SDK_TEST_MODE", target)
                .WithEnvironment(IntegrationTestMarker, "1");

            if (target == "emulator")
            {
                builder.AddPerlScript(
                    "tool-table-protocol-capture",
                    "../scripts",
                    "table-protocol-capture.pl")
                    .WithReference(tables)
                    .WaitFor(tables)
                    .WithExplicitStart();

                builder.AddPerlScript(
                    "example-table-transaction",
                    "../../examples",
                    "table-transaction.pl")
                    .WithReference(tables)
                    .WaitFor(tables)
                    .WithExplicitStart();

                builder.AddPerlScript(
                    "test-emulator-table-http-opt-in",
                    "../../tests/integration/storage",
                    "table-http-opt-in.t")
                    .WithReference(tables)
                    .WaitFor(tables)
                    .WithExplicitStart()
                    .WithEnvironment("AZURE_SDK_TEST_MODE", target)
                    .WithEnvironment(IntegrationTestMarker, "1");
            }

            if (target == "live")
            {
                builder.AddPerlScript(
                    "test-04-portal-visual-check",
                    "../../tests/integration/storage",
                    "table-portal-visual-check.t")
                    .WithReference(tables)
                    .WaitFor(tables)
                    .WithExplicitStart()
                    .WithEnvironment("AZURE_SDK_TEST_MODE", target)
                    .WithEnvironment(IntegrationTestMarker, "1");

                builder.ConfigureLiveStorageConsumers(tables);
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