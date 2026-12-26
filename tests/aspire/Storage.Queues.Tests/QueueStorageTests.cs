using Xunit;
using Xunit.Abstractions;

namespace Storage.Queues.Tests;

public sealed class QueueStorageTests(
    QueueStorageAppFixture fixture,
    ITestOutputHelper output) : IClassFixture<QueueStorageAppFixture>
{
    [Fact]
    [Trait("Category", "Integration")]
    public async Task AppHostContract_ReceivesExpectedEnvironment_Succeeds()
    {
        var resourceOutput = await fixture.RunResourceAsync("test-01-connection-wiring");

        output.WriteLine(fixture.GetAppHostOutput());
        output.WriteLine(resourceOutput);
    }

    [Fact]
    [Trait("Category", "Integration")]
    public async Task QueueStorage_PerformsCrudMessagingAndPaging_Succeeds()
    {
        var resourceOutput = await fixture.RunResourceAsync("test-02-queue-crud-and-messages");

        output.WriteLine(fixture.GetAppHostOutput());
        output.WriteLine(resourceOutput);
    }

    [Fact]
    [Trait("Category", "Integration")]
    public async Task QueueSas_PeeksWithoutAccountKey_AndDeniesSend()
    {
        var resourceOutput = await fixture.RunResourceAsync("test-03-queue-sas-auth");

        output.WriteLine(fixture.GetAppHostOutput());
        output.WriteLine(resourceOutput);
    }

    [Fact]
    [Trait("Category", "Integration")]
    public async Task QueueHttpOptIn_RejectsUnoptedAndMismatched_AndAllowsMatchingEndpoint()
    {
        var resourceOutput = await fixture.RunResourceAsync("test-emulator-queue-http-opt-in");

        output.WriteLine(fixture.GetAppHostOutput());
        output.WriteLine(resourceOutput);
    }
}