using PerlAzureSdk.AspireTesting;

namespace Storage.Queues.Tests;

/// <summary>
/// Binds the shared Perl resource fixture to the Queue HTTP opt-in AppHost.
/// </summary>
public sealed class QueueHttpOptInAppFixture : PerlResourceTestFixture<Projects.Storage_Queues_HttpOptIn_AppHost>
{
}
