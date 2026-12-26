using Aspire.Hosting.ApplicationModel;
using PerlAzureSdk.AppHost.Commands;

var builder = CreateBuilder(args);
builder.Build().Run();

/// <summary>
/// Configures the Queue Storage Aspire AppHost.
/// </summary>
public partial class Program
{
    private const string IntegrationTestMarker = "ASPIRE_INTEGRATION_TESTS";

    /// <summary>
    /// Creates and configures the Queue Storage AppHost builder without starting the host.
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

            IResourceBuilder<IResourceWithConnectionString> queues;
            if (target == "live")
            {
                queues = builder.AddLiveStorageConnectionString<Program>(args, "queues");
            }
            else
            {
                var storage = builder.AddAzureStorage("storage").RunAsEmulator();
                queues = storage.AddQueues("queues");
            }

            builder.AddPerlScript(
                "test-01-connection-wiring",
                "../../tests/integration/apphost",
                "connection-wiring.t")
                .WithReference(queues)
                .WaitFor(queues)
                .WithExplicitStart()
                .WithEnvironment("AZURE_SDK_TEST_SERVICE", "queue")
                .WithEnvironment("AZURE_SDK_TEST_MODE", target)
                .WithEnvironment("AZURE_SDK_TEST_SUITE", "integration")
                .WithEnvironment(IntegrationTestMarker, "1");

            builder.AddPerlScript(
                "test-02-queue-crud-and-messages",
                "../../tests/integration/storage",
                "queue-crud-and-messages.t")
                .WithReference(queues)
                .WaitFor(queues)
                .WithExplicitStart()
                .WithEnvironment("AZURE_SDK_TEST_MODE", target)
                .WithEnvironment(IntegrationTestMarker, "1");

            builder.AddPerlScript(
                "test-03-queue-sas-auth",
                "../../tests/integration/storage",
                "queue-sas-auth.t")
                .WithReference(queues)
                .WaitFor(queues)
                .WithExplicitStart()
                .WithEnvironment("AZURE_SDK_TEST_MODE", target)
                .WithEnvironment(IntegrationTestMarker, "1");

            if (target == "emulator")
            {
                builder.AddPerlScript(
                    "tool-queue-protocol-capture",
                    "../scripts",
                    "queue-protocol-capture.pl")
                    .WithReference(queues)
                    .WaitFor(queues)
                    .WithExplicitStart();

                builder.AddPerlScript(
                    "example-queue-send-receive",
                    "../../examples",
                    "queue-send-receive.pl")
                    .WithReference(queues)
                    .WaitFor(queues)
                    .WithExplicitStart();

                builder.AddPerlScript(
                    "test-emulator-queue-http-opt-in",
                    "../../tests/integration/storage",
                    "queue-http-opt-in.t")
                    .WithReference(queues)
                    .WaitFor(queues)
                    .WithExplicitStart()
                    .WithEnvironment("AZURE_SDK_TEST_MODE", target)
                    .WithEnvironment(IntegrationTestMarker, "1");
            }

            if (target == "live")
            {
                builder.AddPerlScript(
                    "test-04-portal-visual-check",
                    "../../tests/integration/storage",
                    "queue-portal-visual-check.t")
                    .WithReference(queues)
                    .WaitFor(queues)
                    .WithExplicitStart()
                    .WithEnvironment("AZURE_SDK_TEST_MODE", target)
                    .WithEnvironment(IntegrationTestMarker, "1");

                builder.ConfigureLiveStorageConsumers(queues);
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