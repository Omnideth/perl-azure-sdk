using Aspire.Hosting;
using Aspire.Hosting.ApplicationModel;
using Aspire.Hosting.Testing;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Xunit;

namespace PerlAzureSdk.AspireTesting;

/// <summary>
/// Owns one Aspire application for an xUnit class and executes explicit Perl resources.
/// </summary>
/// <typeparam name="TEntryPoint">Generated project entry-point type for the AppHost.</typeparam>
public class PerlResourceTestFixture<TEntryPoint> : IAsyncLifetime
    where TEntryPoint : class
{
    private const int MaximumOutputCharacters = 64 * 1024;
    private static readonly TimeSpan DefaultStartupTimeout = TimeSpan.FromSeconds(60);
    private static readonly TimeSpan DefaultResourceTimeout = TimeSpan.FromMinutes(2);
    private readonly BoundedLogCollector _logs = new();
    private readonly TimeSpan _startupTimeout;
    private readonly TimeSpan _resourceTimeout;
    private DistributedApplication? _application;

    /// <summary>
    /// Initializes a fixture with default startup and resource timeouts.
    /// </summary>
    protected PerlResourceTestFixture()
        : this(DefaultStartupTimeout, DefaultResourceTimeout)
    {
    }

    /// <summary>
    /// Initializes a fixture with bounded startup and resource execution timeouts.
    /// </summary>
    /// <param name="startupTimeout">Maximum AppHost build and startup duration.</param>
    /// <param name="resourceTimeout">Maximum explicit resource execution duration.</param>
    protected PerlResourceTestFixture(TimeSpan startupTimeout, TimeSpan resourceTimeout)
    {
        ArgumentOutOfRangeException.ThrowIfLessThanOrEqual(startupTimeout, TimeSpan.Zero);
        ArgumentOutOfRangeException.ThrowIfLessThanOrEqual(resourceTimeout, TimeSpan.Zero);

        _startupTimeout = startupTimeout;
        _resourceTimeout = resourceTimeout;
    }

    /// <summary>
    /// Builds and starts the AppHost once for the xUnit class fixture.
    /// </summary>
    public async Task InitializeAsync()
    {
        using var timeout = new CancellationTokenSource(_startupTimeout);
        var builder = await DistributedApplicationTestingBuilder
            .CreateAsync<TEntryPoint>(["AzureSdk:Target=emulator"], timeout.Token);
        builder.Services.AddLogging(logging =>
        {
            logging.ClearProviders();
            logging.AddProvider(_logs);
        });

        try
        {
            _application = await builder.BuildAsync(timeout.Token);
            await _application.StartAsync(timeout.Token);
        }
        catch
        {
            if (_application is not null)
            {
                await _application.DisposeAsync();
                _application = null;
            }

            throw;
        }
    }

    private static readonly HashSet<string> SensitiveConnectionStringKeys = new(StringComparer.OrdinalIgnoreCase)
    {
        "AccountKey",
        "SharedAccessKey",
        "SharedAccessSignature",
        "Secret",
        "Password",
    };

    /// <summary>
    /// Starts one explicit Perl resource and requires a finished state with exit code zero.
    /// </summary>
    /// <param name="resourceName">Aspire resource name.</param>
    /// <param name="cancellationToken">External test cancellation token.</param>
    /// <returns>Bounded, redacted resource output.</returns>
    public async Task<string> RunResourceAsync(
        string resourceName,
        CancellationToken cancellationToken = default)
    {
        var (terminalState, exitCode, output) = await ExecuteResourceAsync(resourceName, cancellationToken);

        if (!string.Equals(terminalState, KnownResourceStates.Finished, StringComparison.OrdinalIgnoreCase)
            || exitCode is not 0)
        {
            throw CreateFailure(
                resourceName,
                terminalState,
                exitCode,
                output,
                $"Perl resource '{resourceName}' ended in state '{terminalState ?? "<unknown>"}' "
                    + $"with exit code {exitCode?.ToString() ?? "<none>"}.");
        }

        return output;
    }

    /// <summary>
    /// Starts one explicit Perl resource and requires it to finish with a non-zero exit code.
    /// </summary>
    /// <param name="resourceName">Aspire resource name.</param>
    /// <param name="cancellationToken">External test cancellation token.</param>
    /// <returns>The terminal execution result containing the non-zero exit code and redacted output.</returns>
    public async Task<PerlResourceExecutionResult> RunResourceExpectingFailureAsync(
        string resourceName,
        CancellationToken cancellationToken = default)
    {
        var (terminalState, exitCode, output) = await ExecuteResourceAsync(resourceName, cancellationToken);

        if (!string.Equals(terminalState, KnownResourceStates.Finished, StringComparison.OrdinalIgnoreCase)
            || exitCode is null)
        {
            throw CreateFailure(
                resourceName,
                terminalState,
                exitCode,
                output,
                $"Expected Perl resource '{resourceName}' to fail cleanly, but it ended in state "
                    + $"'{terminalState ?? "<unknown>"}' with exit code {exitCode?.ToString() ?? "<none>"}.");
        }

        if (exitCode.Value == 0)
        {
            throw CreateFailure(
                resourceName,
                terminalState,
                exitCode,
                output,
                $"Expected Perl resource '{resourceName}' to fail, but it finished with exit code 0.");
        }

        return new PerlResourceExecutionResult(resourceName, terminalState!, exitCode.Value, output);
    }

    /// <summary>
    /// Verifies that raw secret values from an Aspire connection-string resource do not appear in output.
    /// </summary>
    /// <param name="connectionResourceName">Aspire resource name that supplies the connection string.</param>
    /// <param name="output">Captured resource output to inspect.</param>
    /// <param name="cancellationToken">External test cancellation token.</param>
    public async Task AssertNoSecretLeakAsync(
        string connectionResourceName,
        string output,
        CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(connectionResourceName);
        ArgumentNullException.ThrowIfNull(output);

        var application = _application
            ?? throw new InvalidOperationException("The Aspire test fixture has not been initialized.");

        var connectionString = await application.GetConnectionStringAsync(
            connectionResourceName,
            cancellationToken);
        if (string.IsNullOrEmpty(connectionString))
        {
            throw new InvalidOperationException(
                $"Aspire resource '{connectionResourceName}' did not supply a connection string.");
        }

        if (output.Contains(connectionString, StringComparison.Ordinal))
        {
            throw new InvalidOperationException(
                $"Resource output leaked the full connection string from resource '{connectionResourceName}'.");
        }

        foreach (var part in connectionString.Split(';', StringSplitOptions.RemoveEmptyEntries))
        {
            var separator = part.IndexOf('=');
            if (separator <= 0 || separator == part.Length - 1)
            {
                continue;
            }

            var key = part[..separator].Trim();
            var value = part[(separator + 1)..].Trim();
            if (!SensitiveConnectionStringKeys.Contains(key) || value.Length == 0)
            {
                continue;
            }

            if (output.Contains(value, StringComparison.Ordinal))
            {
                throw new InvalidOperationException(
                    $"Resource output leaked secret '{key}' from connection resource '{connectionResourceName}'.");
            }
        }
    }

    private async Task<(string? TerminalState, int? ExitCode, string Output)> ExecuteResourceAsync(
        string resourceName,
        CancellationToken cancellationToken)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(resourceName);
        var application = _application
            ?? throw new InvalidOperationException("The Aspire test fixture has not been initialized.");

        var logPosition = _logs.GetPosition();
        using (var startTimeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken))
        {
            startTimeout.CancelAfter(_startupTimeout);

            ExecuteCommandResult startResult;
            try
            {
                startResult = await application.ResourceCommands.ExecuteCommandAsync(
                    resourceName,
                    KnownResourceCommands.StartCommand,
                    startTimeout.Token);
            }
            catch (OperationCanceledException) when (!cancellationToken.IsCancellationRequested)
            {
                throw CreateFailure(
                    resourceName,
                    state: null,
                    exitCode: null,
                    GetResourceOutput(resourceName, logPosition),
                    $"Perl resource '{resourceName}' start command exceeded the {_startupTimeout} timeout.");
            }

            if (!startResult.Success)
            {
                cancellationToken.ThrowIfCancellationRequested();
                var startFailureOutput = GetResourceOutput(resourceName, logPosition);
                if (startTimeout.IsCancellationRequested)
                {
                    throw CreateFailure(
                        resourceName,
                        state: null,
                        exitCode: null,
                        startFailureOutput,
                        $"Perl resource '{resourceName}' start command exceeded the {_startupTimeout} timeout.");
                }

                throw CreateFailure(
                    resourceName,
                    state: null,
                    exitCode: null,
                    startFailureOutput,
                    startResult.Message ?? "Aspire rejected the resource start command.");
            }
        }

        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeout.CancelAfter(_resourceTimeout);

        try
        {
            var terminalEvent = await application.ResourceNotifications.WaitForResourceAsync(
                resourceName,
                resourceEvent => resourceEvent.Snapshot.State is { Text: var state }
                    && KnownResourceStates.TerminalStates.Contains(state, StringComparer.OrdinalIgnoreCase),
                timeout.Token);
            var terminalState = terminalEvent.Snapshot.State?.Text;
            var exitCode = terminalEvent.Snapshot.ExitCode;
            var output = GetResourceOutput(resourceName, logPosition);

            return (terminalState, exitCode, output);
        }
        catch (OperationCanceledException) when (!cancellationToken.IsCancellationRequested)
        {
            throw CreateFailure(
                resourceName,
                state: null,
                exitCode: null,
                GetResourceOutput(resourceName, logPosition),
                $"Perl resource '{resourceName}' exceeded the {_resourceTimeout} timeout.");
        }
    }

    /// <summary>
    /// Executes one structured Aspire resource command with named inputs.
    /// </summary>
    /// <param name="resourceName">Aspire resource name.</param>
    /// <param name="commandName">Registered resource command name.</param>
    /// <param name="arguments">Named command inputs.</param>
    /// <param name="cancellationToken">External test cancellation token.</param>
    /// <returns>The structured command result.</returns>
    public async Task<ExecuteCommandResult> ExecuteCommandAsync(
        string resourceName,
        string commandName,
        IReadOnlyDictionary<string, string?> arguments,
        CancellationToken cancellationToken = default)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(resourceName);
        ArgumentException.ThrowIfNullOrWhiteSpace(commandName);
        ArgumentNullException.ThrowIfNull(arguments);
        var application = _application
            ?? throw new InvalidOperationException("The Aspire test fixture has not been initialized.");

        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeout.CancelAfter(_resourceTimeout);

        await application.ResourceNotifications.WaitForResourceAsync(
            resourceName,
            resourceEvent => string.Equals(
                resourceEvent.Snapshot.State?.Text,
                KnownResourceStates.Running,
                StringComparison.OrdinalIgnoreCase),
            timeout.Token);

        var inputs = new InteractionInputCollection(arguments
            .Select(argument => new InteractionInput
            {
                Name = argument.Key,
                InputType = InputType.Text,
                Value = argument.Value,
            })
            .ToArray());

        return await application.ResourceCommands.ExecuteCommandAsync(
            resourceName,
            commandName,
            inputs,
            timeout.Token);
    }

    /// <summary>
    /// Stops and disposes the Aspire application after the xUnit class completes.
    /// </summary>
    public async Task DisposeAsync()
    {
        if (_application is null)
        {
            return;
        }

        await _application.DisposeAsync();
        _application = null;
    }

    private static PerlResourceExecutionException CreateFailure(
        string resourceName,
        string? state,
        int? exitCode,
        string output,
        string message)
    {
        return new PerlResourceExecutionException(resourceName, state, exitCode, output, message);
    }

    /// <summary>
    /// Gets bounded, redacted AppHost output captured since fixture startup.
    /// </summary>
    public string GetAppHostOutput()
    {
        return _logs.GetOutput(
            position: 0,
            category => !category.Contains(".Resources.", StringComparison.Ordinal),
            MaximumOutputCharacters);
    }

    private string GetResourceOutput(string resourceName, long logPosition)
    {
        var categorySuffix = $".Resources.{resourceName}";
        return _logs.GetOutput(
            logPosition,
            category => category.EndsWith(categorySuffix, StringComparison.Ordinal),
            MaximumOutputCharacters);
    }
}