using System.Text.RegularExpressions;
using Aspire.Hosting;
using Aspire.Hosting.ApplicationModel;
using Microsoft.Extensions.DependencyInjection;

namespace PerlAzureSdk.AppHost.Commands;

/// <summary>
/// Identifies the Azure Storage sub-service exercised by an HTTP opt-in feature AppHost.
/// </summary>
public enum StorageHttpOptInService
{
    /// <summary>Azure Blob Storage.</summary>
    Blobs,

    /// <summary>Azure Queue Storage.</summary>
    Queues,

    /// <summary>Azure Table Storage.</summary>
    Tables,
}

/// <summary>
/// Registers single-behavior Storage HTTP opt-in Perl test resources and injects Aspire-managed
/// connection strings and non-loopback endpoint wiring.
/// </summary>
public static partial class StorageHttpOptInConfiguration
{
    private const string SyntheticNonLoopbackHost = "azurite.internal";
    private const string SyntheticWrongHost = "other.internal";

    private const string RejectScriptFile = "reject-invalid-configuration.pl";
    private const string AllowRoundTripScriptFile = "allow-matching-endpoint-round-trip.pl";

    private static readonly CaseDefinition[] Cases =
    [
        new(
            "http-opt-in-reject-derived-http",
            RejectScriptFile,
            CaseKind.RejectDerivedHttp,
            "derived DefaultEndpointsProtocol=http was accepted"),
        new(
            "http-opt-in-reject-unopted-non-loopback",
            RejectScriptFile,
            CaseKind.RejectUnoptedNonLoopback,
            "unopted non-loopback HTTP endpoint was accepted"),
        new(
            "http-opt-in-reject-mismatch-path",
            RejectScriptFile,
            CaseKind.RejectMismatchPath,
            "path-mismatched allow_http_endpoint was accepted"),
        new(
            "http-opt-in-reject-mismatch-port",
            RejectScriptFile,
            CaseKind.RejectMismatchPort,
            "port-mismatched allow_http_endpoint was accepted"),
        new(
            "http-opt-in-reject-mismatch-host",
            RejectScriptFile,
            CaseKind.RejectMismatchHost,
            "host-mismatched allow_http_endpoint was accepted"),
        new(
            "http-opt-in-reject-malformed-https-scheme",
            RejectScriptFile,
            CaseKind.RejectMalformedHttpsScheme,
            "https allow_http_endpoint was accepted"),
        new(
            "http-opt-in-reject-malformed-userinfo",
            RejectScriptFile,
            CaseKind.RejectMalformedUserinfo,
            "userinfo allow_http_endpoint was accepted"),
        new(
            "http-opt-in-reject-malformed-query",
            RejectScriptFile,
            CaseKind.RejectMalformedQuery,
            "query-bearing allow_http_endpoint was accepted"),
        new(
            "http-opt-in-reject-sas-opt-in",
            RejectScriptFile,
            CaseKind.RejectSasOptIn,
            "SAS connection string accepted allow_http_endpoint"),
        new(
            "http-opt-in-allow-matching-endpoint-round-trip",
            AllowRoundTripScriptFile,
            CaseKind.AllowMatchingEndpointRoundTrip,
            UnexpectedSuccessReason: null),
    ];

    /// <summary>
    /// Registers the 10 per-behavior Storage HTTP opt-in Perl resources against an Azurite resource.
    /// </summary>
    /// <param name="builder">Feature AppHost builder.</param>
    /// <param name="storageResource">Azurite Blobs, Queues, or Tables connection-string resource.</param>
    /// <param name="service">Storage sub-service being tested.</param>
    /// <param name="scriptDirectory">Relative directory containing the per-behavior Perl scripts.</param>
    public static void AddStorageHttpOptInCases(
        this IDistributedApplicationBuilder builder,
        IResourceBuilder<IResourceWithConnectionString> storageResource,
        StorageHttpOptInService service,
        string scriptDirectory)
    {
        ArgumentNullException.ThrowIfNull(builder);
        ArgumentNullException.ThrowIfNull(storageResource);
        ArgumentException.ThrowIfNullOrWhiteSpace(scriptDirectory);

        var relay = new StorageHttpOptInRelay();
        builder.Services.AddHostedService(_ => new StorageHttpOptInRelayLifecycleService(relay));

        foreach (var testCase in Cases)
        {
            var script = builder.AddPerlScript(testCase.ResourceName, scriptDirectory, testCase.ScriptFile)
                .WaitFor(storageResource)
                .WithExplicitStart()
                .WithEnvironment("ASPIRE_INTEGRATION_TESTS", "1")
                .WithEnvironment(async context =>
                {
                    var rawConnectionString = await storageResource.Resource.GetConnectionStringAsync(context.CancellationToken)
                        ?? throw new InvalidOperationException(
                            $"Aspire resource '{storageResource.Resource.Name}' did not supply a connection string.");

                    var inputs = await BuildCaseInputsAsync(
                        rawConnectionString,
                        service,
                        testCase.Kind,
                        relay,
                        context.CancellationToken);

                    context.EnvironmentVariables["TEST_STORAGE_CONNECTION_STRING"] = inputs.ConnectionString;
                    if (inputs.AllowHttpEndpoint is not null)
                    {
                        context.EnvironmentVariables["TEST_ALLOW_HTTP_ENDPOINT"] = inputs.AllowHttpEndpoint;
                    }
                });

            if (testCase.UnexpectedSuccessReason is not null)
            {
                script.WithArgs(testCase.UnexpectedSuccessReason);
            }
        }
    }

    internal static async Task<CaseInputs> BuildCaseInputsAsync(
        string rawConnectionString,
        StorageHttpOptInService service,
        CaseKind kind,
        StorageHttpOptInRelay? relay,
        CancellationToken cancellationToken)
    {
        var parsed = ParseAzuriteConnectionString(rawConnectionString, service);

        if (kind == CaseKind.AllowMatchingEndpointRoundTrip)
        {
            ArgumentNullException.ThrowIfNull(relay);

            var (relayHost, relayPort) = await relay.GetNonLoopbackAuthorityAsync(
                parsed.LoopbackHost,
                parsed.LoopbackPort,
                cancellationToken);

            var reachableEndpoint = ReplaceAuthority(parsed.LoopbackEndpoint, relayHost, relayPort);
            var reachableConnectionString = ReplaceEndpointInConnectionString(
                rawConnectionString,
                parsed.EndpointKey,
                reachableEndpoint);

            return new CaseInputs(reachableConnectionString, reachableEndpoint);
        }

        var nonLoopbackEndpoint = ReplaceAuthority(parsed.LoopbackEndpoint, SyntheticNonLoopbackHost, parsed.LoopbackPort);
        var nonLoopbackConnectionString = ReplaceEndpointInConnectionString(
            rawConnectionString,
            parsed.EndpointKey,
            nonLoopbackEndpoint);
        var wrongPort = parsed.LoopbackPort == 65535 ? 65534 : parsed.LoopbackPort + 1;

        return kind switch
        {
            CaseKind.RejectDerivedHttp => new CaseInputs(
                $"DefaultEndpointsProtocol=http;AccountName=devstoreaccount1;AccountKey={parsed.AccountKey}",
                AllowHttpEndpoint: null),
            CaseKind.RejectUnoptedNonLoopback => new CaseInputs(
                nonLoopbackConnectionString,
                AllowHttpEndpoint: null),
            CaseKind.RejectMismatchPath => new CaseInputs(
                nonLoopbackConnectionString,
                $"{nonLoopbackEndpoint}/wrong"),
            CaseKind.RejectMismatchPort => new CaseInputs(
                nonLoopbackConnectionString,
                ReplaceAuthority(parsed.LoopbackEndpoint, SyntheticNonLoopbackHost, wrongPort)),
            CaseKind.RejectMismatchHost => new CaseInputs(
                nonLoopbackConnectionString,
                ReplaceAuthority(parsed.LoopbackEndpoint, SyntheticWrongHost, parsed.LoopbackPort)),
            CaseKind.RejectMalformedHttpsScheme => new CaseInputs(
                nonLoopbackConnectionString,
                "https://" + nonLoopbackEndpoint["http://".Length..]),
            CaseKind.RejectMalformedUserinfo => new CaseInputs(
                nonLoopbackConnectionString,
                "http://user:pass@" + nonLoopbackEndpoint["http://".Length..]),
            CaseKind.RejectMalformedQuery => new CaseInputs(
                nonLoopbackConnectionString,
                $"{nonLoopbackEndpoint}?sig=x"),
            CaseKind.RejectSasOptIn => new CaseInputs(
                $"{parsed.EndpointKey}={nonLoopbackEndpoint};SharedAccessSignature=sp=r&sig=synthetic",
                nonLoopbackEndpoint),
            _ => throw new ArgumentOutOfRangeException(nameof(kind), kind, "Unsupported HTTP opt-in test case."),
        };
    }

    private static ParsedAzuriteConnection ParseAzuriteConnectionString(
        string connectionString,
        StorageHttpOptInService service)
    {
        var endpointKey = service switch
        {
            StorageHttpOptInService.Blobs => "BlobEndpoint",
            StorageHttpOptInService.Queues => "QueueEndpoint",
            StorageHttpOptInService.Tables => "TableEndpoint",
            _ => throw new ArgumentOutOfRangeException(nameof(service), service, "Unsupported Storage service."),
        };

        var endpointMatch = Regex.Match(
            connectionString,
            $@"(?:^|;){Regex.Escape(endpointKey)}=(http://(?:127\.0\.0\.1|localhost|\[::1\]):(\d+)(?:/[^;]*)?)",
            RegexOptions.IgnoreCase);
        if (!endpointMatch.Success)
        {
            throw new InvalidOperationException(
                $"Expected a loopback HTTP {endpointKey} in the Aspire Azurite connection string.");
        }

        var loopbackEndpoint = endpointMatch.Groups[1].Value;
        var uri = new Uri(loopbackEndpoint, UriKind.Absolute);
        var loopbackHost = uri.Host.Trim('[', ']');
        var loopbackPort = int.Parse(endpointMatch.Groups[2].Value);

        var accountKeyMatch = AccountKeyRegex().Match(connectionString);
        if (!accountKeyMatch.Success)
        {
            throw new InvalidOperationException("Aspire Azurite connection string did not include AccountKey.");
        }

        return new ParsedAzuriteConnection(
            endpointKey,
            loopbackEndpoint,
            loopbackHost,
            loopbackPort,
            accountKeyMatch.Groups[1].Value);
    }

    private static string ReplaceAuthority(string loopbackEndpoint, string newHost, int newPort)
    {
        return LoopbackAuthorityRegex().Replace(loopbackEndpoint, $"http://{newHost}:{newPort}", count: 1);
    }

    private static string ReplaceEndpointInConnectionString(
        string connectionString,
        string endpointKey,
        string newEndpoint)
    {
        return Regex.Replace(
            connectionString,
            $@"(^|;){Regex.Escape(endpointKey)}=http://(?:127\.0\.0\.1|localhost|\[::1\]):\d+(?:/[^;]*)?",
            $"$1{endpointKey}={newEndpoint}",
            RegexOptions.IgnoreCase);
    }

    [GeneratedRegex(@"(?:^|;)AccountKey=([^;]+)", RegexOptions.IgnoreCase)]
    private static partial Regex AccountKeyRegex();

    [GeneratedRegex(@"^http://(?:127\.0\.0\.1|localhost|\[::1\]):\d+", RegexOptions.IgnoreCase)]
    private static partial Regex LoopbackAuthorityRegex();

    internal enum CaseKind
    {
        RejectDerivedHttp,
        RejectUnoptedNonLoopback,
        RejectMismatchPath,
        RejectMismatchPort,
        RejectMismatchHost,
        RejectMalformedHttpsScheme,
        RejectMalformedUserinfo,
        RejectMalformedQuery,
        RejectSasOptIn,
        AllowMatchingEndpointRoundTrip,
    }

    private sealed record CaseDefinition(
        string ResourceName,
        string ScriptFile,
        CaseKind Kind,
        string? UnexpectedSuccessReason);

    internal sealed record CaseInputs(string ConnectionString, string? AllowHttpEndpoint);

    private sealed record ParsedAzuriteConnection(
        string EndpointKey,
        string LoopbackEndpoint,
        string LoopbackHost,
        int LoopbackPort,
        string AccountKey);
}
