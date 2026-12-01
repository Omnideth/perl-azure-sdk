using PerlAzureSdk.AspireTesting;

namespace PerlAzureSdk.AspireTesting.Tests;

/// <summary>
/// Binds the probe AppHost to a short resource timeout.
/// </summary>
public sealed class TimeoutTestingAppFixture
    : PerlResourceTestFixture<Projects.PerlAzureSdk_Testing_AppHost>
{
    /// <summary>
    /// Initializes the probe fixture with enough time to launch Perl and flush initial output on CI before cancellation.
    /// </summary>
    public TimeoutTestingAppFixture()
        : base(TimeSpan.FromSeconds(60), TimeSpan.FromSeconds(10))
    {
    }
}