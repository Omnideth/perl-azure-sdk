using System.Data.Common;
using System.Text.RegularExpressions;
using Aspire.Hosting;
using Aspire.Hosting.ApplicationModel;

namespace PerlAzureSdk.AppHost.Commands;

/// <summary>
/// Shares disposable Storage credentials and Perl certificate trust across live AppHosts.
/// </summary>
public static class StorageLiveTestConfiguration
{
    /// <summary>
    /// Registers an exact, masked connection-string prompt without rejecting missing input.
    /// </summary>
    /// <typeparam name="TEntryPoint">AppHost type identifying its own user-secret store.</typeparam>
    /// <param name="builder">Live AppHost builder.</param>
    /// <param name="args">AppHost arguments, reapplied after user secrets and environment variables.</param>
    /// <param name="name">Storage connection resource: blobs, queues, or tables.</param>
    /// <returns>The resource referenced by the Storage test consumers.</returns>
    public static IResourceBuilder<IResourceWithConnectionString> AddLiveStorageConnectionString<TEntryPoint>(
        this IDistributedApplicationBuilder builder, string[] args, string name)
        where TEntryPoint : class
    {
        ArgumentNullException.ThrowIfNull(builder);
        ArgumentNullException.ThrowIfNull(args);
        var service = GetService(name);

        var connectionString = LiveTestConfiguration.AddConnectionString<TEntryPoint>(
            builder, args, name, value => ValidateLiveConnectionString(value, name));
        builder.CreateResourceBuilder<ParameterResource>(connectionString.Resource.Name)
            .WithDescription(
                "Paste the complete connection string from Azure portal > Storage account > "
                + "Access keys > key1 or key2 > Connection string. It must contain AccountName "
                + "and AccountKey for a disposable perlsdklive-prefixed account. "
                + $"Do not enter a key alone, a {service} URL, or a SAS token/connection string.")
            .WithCustomInput(parameter => new()
            {
                Name = parameter.Name,
                Label = "Azure Storage account connection string (Shared Key)",
                InputType = InputType.SecretText,
                Required = true,
                Description = parameter.Description,
                EnableDescriptionMarkdown = parameter.EnableDescriptionMarkdown,
                Placeholder = "DefaultEndpointsProtocol=https;AccountName=perlsdklive12345;"
                    + "AccountKey=...;EndpointSuffix=core.windows.net",
            });
        return connectionString;
    }

    /// <summary>
    /// Preserves normal Perl TLS trust and validates dashboard input before each process starts.
    /// </summary>
    /// <param name="builder">Live AppHost after registering all executable consumers.</param>
    /// <param name="connectionString">The live Storage credential resource.</param>
    public static void ConfigureLiveStorageConsumers(
        this IDistributedApplicationBuilder builder,
        IResourceBuilder<IResourceWithConnectionString> connectionString)
    {
        LiveTestConfiguration.ConfigureConsumers(
            builder, connectionString,
            value => ValidateLiveConnectionString(value, connectionString.Resource.Name));
    }

    private static string GetService(string name) => name switch
    {
        "blobs" => "Blob",
        "queues" => "Queue",
        "tables" => "Table",
        _ => throw new ArgumentOutOfRangeException(nameof(name), "Unknown Storage connection resource."),
    };

    // Reject unsafe targets without including owner credentials in errors.
    private static void ValidateLiveConnectionString(string? connectionString, string name)
    {
        var service = GetService(name);
        if (string.IsNullOrWhiteSpace(connectionString))
        {
            throw new InvalidOperationException(
                $"Live {service} tests require ConnectionStrings:{name}. Enter it in the dashboard, "
                + $"store it in this AppHost's user secrets, or set ConnectionStrings__{name}; "
                + "never pass credentials as arguments.");
        }

        var fields = new DbConnectionStringBuilder();
        try
        {
            fields.ConnectionString = connectionString;
        }
        catch (ArgumentException)
        {
            throw new InvalidOperationException($"ConnectionStrings:{name} is not a valid Storage connection string.");
        }

        if (!fields.TryGetValue("AccountName", out var account)
            || account is not string accountName
            || !Regex.IsMatch(accountName, @"\Aperlsdklive[a-z0-9]{0,13}\z")
            || !fields.TryGetValue("AccountKey", out var key)
            || key is not string { Length: > 0 }
            || fields.ContainsKey("SharedAccessSignature")
            || fields.ContainsKey("UseDevelopmentStorage"))
        {
            throw new InvalidOperationException(
                $"Live {service} tests require a disposable perlsdklive-prefixed account and an AccountKey.");
        }

        var expectedEndpoint = $"https://{accountName}.{service.ToLowerInvariant()}.core.windows.net";
        if ((fields.TryGetValue("DefaultEndpointsProtocol", out var protocol) && !Equals(protocol, "https"))
            || (fields.TryGetValue("EndpointSuffix", out var suffix) && !Equals(suffix, "core.windows.net"))
            || (fields.TryGetValue($"{service}Endpoint", out var endpoint)
                && (endpoint is not string endpointText || endpointText.TrimEnd('/') != expectedEndpoint)))
        {
            throw new InvalidOperationException(
                $"Live {service} tests require the disposable account's HTTPS endpoint in public Azure.");
        }
    }
}
