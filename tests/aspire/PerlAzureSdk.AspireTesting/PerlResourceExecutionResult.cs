namespace PerlAzureSdk.AspireTesting;

/// <summary>
/// Captures the terminal status, exit code, and bounded redacted output of one executed Perl resource.
/// </summary>
/// <param name="ResourceName">Aspire resource name.</param>
/// <param name="State">Terminal Aspire resource state.</param>
/// <param name="ExitCode">Child process exit code.</param>
/// <param name="Output">Bounded, redacted resource output.</param>
public sealed record PerlResourceExecutionResult(
    string ResourceName,
    string State,
    int ExitCode,
    string Output);
