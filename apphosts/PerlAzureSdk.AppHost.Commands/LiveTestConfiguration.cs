using Aspire.Hosting;
using Aspire.Hosting.ApplicationModel;
using Microsoft.Extensions.Configuration;

namespace PerlAzureSdk.AppHost.Commands;

internal static class LiveTestConfiguration
{
    internal static IResourceBuilder<IResourceWithConnectionString> AddConnectionString<TEntryPoint>(
        IDistributedApplicationBuilder builder,
        string[] args,
        string name,
        Action<string?> validate)
        where TEntryPoint : class
    {
        ArgumentNullException.ThrowIfNull(builder);
        ArgumentNullException.ThrowIfNull(args);

        // CLI launches without a Development profile must still find saved live credentials.
        builder.Configuration
            .AddUserSecrets<TEntryPoint>(optional: true)
            .AddEnvironmentVariables()
            .AddCommandLine(args);
        var value = builder.Configuration.GetConnectionString(name);
        if (string.IsNullOrWhiteSpace(value))
        {
            // Aspire treats an empty configured string as resolved, rather than prompting.
            builder.Configuration[$"ConnectionStrings:{name}"] = null;
        }
        else
        {
            validate(value);
        }

        return builder.AddConnectionString(name, $"{name.ToUpperInvariant()}_CONNECTIONSTRING");
    }

    internal static void ConfigureConsumers(
        IDistributedApplicationBuilder builder,
        IResourceBuilder<IResourceWithConnectionString> connectionString,
        Action<string?> validate)
    {
        ArgumentNullException.ThrowIfNull(builder);
        ArgumentNullException.ThrowIfNull(connectionString);
        foreach (var resource in builder.Resources.OfType<ExecutableResource>())
        {
            builder.CreateResourceBuilder(resource)
                // Aspire's SSL_CERT_DIR override hides Perl's public CA bundle.
                .WithCertificateTrustScope(CertificateTrustScope.None)
                .WithEnvironment(async context =>
                {
                    var value = await connectionString.Resource.GetConnectionStringAsync(context.CancellationToken);
                    validate(value);
                });
        }
    }
}
