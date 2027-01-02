using PerlAzureSdk.AspireTesting;

namespace Storage.Blobs.Tests;

/// <summary>
/// Binds the shared Perl resource fixture to the Blob HTTP opt-in AppHost.
/// </summary>
public sealed class BlobHttpOptInAppFixture : PerlResourceTestFixture<Projects.Storage_Blobs_HttpOptIn_AppHost>
{
}
