using System.Text;
using System.Text.RegularExpressions;

namespace PerlAzureSdk.AspireTesting;

internal static partial class ResourceLogSanitizer
{
    private const string RedactedValue = "[REDACTED]";

    /// <summary>
    /// Removes common Azure credential forms and unsafe control characters from one log line.
    /// </summary>
    public static string Sanitize(string value)
    {
        var redacted = ConnectionStringCredentialRegex().Replace(value, $"${{prefix}}{RedactedValue}");
        redacted = AuthorizationRegex().Replace(redacted, $"${{prefix}}{RedactedValue}");
        redacted = SasQueryRegex().Replace(redacted, $"${{prefix}}{RedactedValue}");

        var sanitized = new StringBuilder(redacted.Length);
        foreach (var character in redacted)
        {
            sanitized.Append(character is '\t' || !char.IsControl(character) ? character : '?');
        }

        return sanitized.ToString();
    }

    [GeneratedRegex(
        @"(?<prefix>(?:^|[;\s])(?:AccountKey|SharedAccessKey|SharedAccessSignature|Secret|Password|Id)=)[^;\r\n]*",
        RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex ConnectionStringCredentialRegex();

    [GeneratedRegex(
        @"(?<prefix>\bAuthorization\s*[:=]\s*)[^\r\n]*",
        RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex AuthorizationRegex();

    [GeneratedRegex(
        @"(?<prefix>[?&](?:sig|se|sp|sv|sr|skoid|sktid|skt|ske|sks|skv)=)[^&\s\r\n]*",
        RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex SasQueryRegex();
}