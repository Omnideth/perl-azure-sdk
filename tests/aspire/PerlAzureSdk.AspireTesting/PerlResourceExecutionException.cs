namespace PerlAzureSdk.AspireTesting;

/// <summary>
/// Reports a Perl resource that failed to start, timed out, or exited unsuccessfully.
/// </summary>
public sealed class PerlResourceExecutionException : Exception
{
    /// <summary>
    /// Initializes a resource execution failure.
    /// </summary>
    /// <param name="resourceName">Aspire resource name.</param>
    /// <param name="state">Last observed Aspire resource state.</param>
    /// <param name="exitCode">Child process exit code when available.</param>
    /// <param name="resourceOutput">Bounded, redacted resource output.</param>
    /// <param name="message">Failure summary.</param>
    public PerlResourceExecutionException(
        string resourceName,
        string? state,
        int? exitCode,
        string resourceOutput,
        string message)
        : base(FormatMessage(message, resourceOutput))
    {
        ResourceName = resourceName;
        State = state;
        ExitCode = exitCode;
        ResourceOutput = resourceOutput;
    }

    /// <summary>
    /// Gets the Aspire resource name.
    /// </summary>
    public string ResourceName { get; }

    /// <summary>
    /// Gets the last observed Aspire resource state.
    /// </summary>
    public string? State { get; }

    /// <summary>
    /// Gets the child process exit code when available.
    /// </summary>
    public int? ExitCode { get; }

    /// <summary>
    /// Gets bounded, redacted resource output.
    /// </summary>
    public string ResourceOutput { get; }

    private static string FormatMessage(string message, string resourceOutput)
    {
        return string.IsNullOrEmpty(resourceOutput)
            ? message
            : $"{message}{Environment.NewLine}Resource output:{Environment.NewLine}{resourceOutput}";
    }
}