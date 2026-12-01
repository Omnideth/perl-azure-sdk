using PerlAzureSdk.AspireTesting;

namespace PerlAzureSdk.AspireTesting.Tests;

/// <summary>
/// Binds the shared fixture to the emulator-free Step 2 probe AppHost.
/// </summary>
public sealed class TestingAppFixture : PerlResourceTestFixture<Projects.PerlAzureSdk_Testing_AppHost>
{
}