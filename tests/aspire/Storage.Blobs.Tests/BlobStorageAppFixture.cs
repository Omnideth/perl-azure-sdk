using PerlAzureSdk.AspireTesting;

namespace Storage.Blobs.Tests;

/// <summary>
/// Binds the shared Perl resource fixture to the Blob Storage AppHost.
/// </summary>
public sealed class BlobStorageAppFixture : PerlResourceTestFixture<Projects.Storage_Blobs_AppHost>
{
}