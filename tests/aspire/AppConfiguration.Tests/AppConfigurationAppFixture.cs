using PerlAzureSdk.AspireTesting;

namespace AppConfiguration.Tests;

/// <summary>
/// Binds the shared Perl resource fixture to the App Configuration AppHost.
/// </summary>
public sealed class AppConfigurationAppFixture
    : PerlResourceTestFixture<Projects.AppConfiguration_AppHost>
{
}