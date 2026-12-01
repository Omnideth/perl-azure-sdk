using System.Text;
using System.Text.RegularExpressions;
using Aspire.Hosting;
using Aspire.Hosting.ApplicationModel;

namespace PerlAzureSdk.AppHost.Commands;

/// <summary>
/// Configures disposable App Configuration live tests without exposing HMAC credentials.
/// </summary>
public static class AppConfigurationLiveTestConfiguration
{
    /// <summary>
    /// Registers a masked read-write connection-string prompt, leaving missing values unresolved.
    /// </summary>
    /// <typeparam name="TEntryPoint">AppHost type identifying its user-secret store.</typeparam>
    /// <param name="builder">Live AppHost builder.</param>
    /// <param name="args">AppHost arguments reapplied after secrets and environment variables.</param>
    /// <returns>The live configuration resource referenced by Perl consumers.</returns>
    public static IResourceBuilder<IResourceWithConnectionString> AddLiveAppConfigurationConnectionString<TEntryPoint>(
        this IDistributedApplicationBuilder builder, string[] args)
        where TEntryPoint : class
    {
        var connectionString = LiveTestConfiguration.AddConnectionString<TEntryPoint>(
            builder, args, "configuration", ValidateLiveConnectionString);
        builder.CreateResourceBuilder<ParameterResource>(connectionString.Resource.Name)
            .WithDescription(
                "Paste the complete connection string from Azure portal > App Configuration store > "
                + "Settings > Access settings > Read-write keys tab > Connection string. "
                + "It must contain Endpoint, Id, and Secret for a disposable perlsdklive-prefixed store "
                + "at its public HTTPS azconfig.io endpoint. Do not enter a read-only connection string, "
                + "an endpoint or key alone, an Azure Storage connection string, or a SAS token.")
            .WithCustomInput(parameter => new()
            {
                Name = parameter.Name,
                Label = "Azure App Configuration connection string (read-write access key)",
                InputType = InputType.SecretText,
                Required = true,
                Description = parameter.Description,
                EnableDescriptionMarkdown = parameter.EnableDescriptionMarkdown,
                Placeholder = "Endpoint=https://perlsdkliveconfig.azconfig.io;Id=...;Secret=...",
            });
        return connectionString;
    }

    /// <summary>
    /// Preserves normal Perl TLS trust and validates resolved credentials before every live launch.
    /// </summary>
    /// <param name="builder">Live AppHost after registering its executable consumers.</param>
    /// <param name="connectionString">The live App Configuration credential resource.</param>
    public static void ConfigureLiveAppConfigurationConsumers(
        this IDistributedApplicationBuilder builder,
        IResourceBuilder<IResourceWithConnectionString> connectionString)
    {
        LiveTestConfiguration.ConfigureConsumers(builder, connectionString, ValidateLiveConnectionString);
    }

    private static void ValidateLiveConnectionString(string? connectionString)
    {
        if (string.IsNullOrWhiteSpace(connectionString))
        {
            throw new InvalidOperationException(
                "Live App Configuration tests require ConnectionStrings:configuration. Enter it in the "
                + "dashboard, save it in this AppHost's user secrets, or set ConnectionStrings__configuration; "
                + "never pass credentials as arguments.");
        }

        if (Encoding.UTF8.GetByteCount(connectionString) > 8 * 1024
            || connectionString.Any(character => character < ' ' || character == '\u007f'))
        {
            throw new InvalidOperationException("ConnectionStrings:configuration is malformed or too long.");
        }

        var fields = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        foreach (var segment in connectionString.Split(';'))
        {
            if (string.IsNullOrWhiteSpace(segment))
            {
                continue;
            }
            var separator = segment.IndexOf('=');
            if (separator < 1 || !fields.TryAdd(segment[..separator].Trim(), segment[(separator + 1)..]))
            {
                throw new InvalidOperationException("ConnectionStrings:configuration contains malformed or duplicate fields.");
            }
        }

        if (!fields.TryGetValue("Endpoint", out var endpoint)
            || !fields.TryGetValue("Id", out var id) || string.IsNullOrWhiteSpace(id)
            || Encoding.UTF8.GetByteCount(id) > 1024
            || !fields.TryGetValue("Secret", out var secret)
            || !Regex.IsMatch(secret, @"\A[A-Za-z0-9+/]+={0,2}\z")
            || !Convert.TryFromBase64String(secret, new byte[secret.Length], out var decodedLength)
            || decodedLength == 0)
        {
            throw new InvalidOperationException(
                "ConnectionStrings:configuration must contain Endpoint, Id, and a Base64 Secret from a read-write access key.");
        }

        if (!Regex.IsMatch(endpoint,
            @"\Ahttps://perlsdklive(?:[a-z0-9-]{0,38}[a-z0-9])?\.azconfig\.io(?::443)?/?\z",
            RegexOptions.IgnoreCase | RegexOptions.CultureInvariant))
        {
            throw new InvalidOperationException(
                "Live App Configuration tests require a disposable perlsdklive-prefixed HTTPS endpoint in public Azure.");
        }
    }
}
