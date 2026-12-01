using Aspire.Hosting.ApplicationModel;
using PerlAzureSdk.AppHost.Commands;

var builder = CreateBuilder(args);
builder.Build().Run();

/// <summary>
/// Configures the App Configuration Aspire AppHost.
/// </summary>
public partial class Program
{
    private const string IntegrationTestMarker = "ASPIRE_INTEGRATION_TESTS";

    /// <summary>
    /// Creates and configures the App Configuration AppHost builder without starting the host.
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

            IResourceBuilder<IResourceWithConnectionString> configuration;
            if (target == "live")
            {
                configuration = builder.AddLiveAppConfigurationConnectionString<Program>(args);
            }
            else
            {
                var emulator = builder.AddAzureAppConfiguration("configuration")
                    .RunAsEmulator(resource => resource
                        .WithEnvironment("Tenant:OutputPageSize", "1"));
                emulator.WithSetValueCommand();
                configuration = emulator;

                builder.AddPerlScript(
                    "tool-config-protocol-capture",
                    "../scripts",
                    "app-configuration-protocol-capture.pl")
                    .WithReference(configuration)
                    .WaitFor(configuration)
                    .WithExplicitStart();

                builder.AddPerlScript(
                    "example-config-crud",
                    "../../examples",
                    "app-configuration-crud.pl")
                    .WithReference(configuration)
                    .WaitFor(configuration)
                    .WithExplicitStart();
            }

            builder.AddPerlScript(
                "test-01-connection-wiring",
                "../../tests/integration/apphost",
                "connection-wiring.t")
                .WithReference(configuration)
                .WaitFor(configuration)
                .WithExplicitStart()
                .WithEnvironment("AZURE_SDK_TEST_SERVICE", "configuration")
                .WithEnvironment("AZURE_SDK_TEST_MODE", target)
                .WithEnvironment("AZURE_SDK_TEST_SUITE", "integration")
                .WithEnvironment(IntegrationTestMarker, "1");

            builder.AddPerlScript(
                "test-02-config-crud-and-paging",
                "../../tests/integration/app-configuration",
                "config-crud-and-paging.t")
                .WithReference(configuration)
                .WaitFor(configuration)
                .WithExplicitStart()
                .WithEnvironment("AZURE_SDK_TEST_MODE", target)
                .WithEnvironment(IntegrationTestMarker, "1");

            if (target == "live")
            {
                builder.AddPerlScript(
                    "test-03-portal-visual-check",
                    "../../tests/integration/app-configuration",
                    "config-portal-visual-check.t")
                    .WithReference(configuration)
                    .WaitFor(configuration)
                    .WithExplicitStart()
                    .WithEnvironment("AZURE_SDK_TEST_MODE", target)
                    .WithEnvironment(IntegrationTestMarker, "1");
            }

            foreach (var resource in builder.Resources.OfType<ExecutableResource>())
            {
                builder.CreateResourceBuilder(resource)
                    .WithEnvironment(async context =>
                    {
                        // Override inherited aliases with this mode's resource, including in emulator tests.
                        context.EnvironmentVariables["CONFIGURATION_CONNECTIONSTRING"] =
                            await configuration.Resource.GetConnectionStringAsync(context.CancellationToken)
                            ?? throw new InvalidOperationException("The App Configuration resource has no connection string.");
                    });
            }

            if (target == "live")
            {
                builder.ConfigureLiveAppConfigurationConsumers(configuration);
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