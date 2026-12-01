using PerlAzureSdk.AspireTesting;

namespace Storage.Queues.Tests;

/// <summary>
/// Binds the shared Perl resource fixture to the Queue Storage AppHost.
/// </summary>
public sealed class QueueStorageAppFixture : PerlResourceTestFixture<Projects.Storage_Queues_AppHost>
{
}