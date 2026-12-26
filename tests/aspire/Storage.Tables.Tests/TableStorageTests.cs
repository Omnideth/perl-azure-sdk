using Xunit;
using Xunit.Abstractions;

namespace Storage.Tables.Tests;

public sealed class TableStorageTests(
    TableStorageAppFixture fixture,
    ITestOutputHelper output) : IClassFixture<TableStorageAppFixture>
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
    public async Task TableStorage_PerformsCrudQueriesAndTransactions_Succeeds()
    {
        var resourceOutput = await fixture.RunResourceAsync("test-02-table-crud-and-txns");

        output.WriteLine(fixture.GetAppHostOutput());
        output.WriteLine(resourceOutput);
    }

    [Fact]
    [Trait("Category", "Integration")]
    public async Task TableSas_ReadsWithoutAccountKey_AndDeniesInsert()
    {
        var resourceOutput = await fixture.RunResourceAsync("test-03-table-sas-auth");

        output.WriteLine(fixture.GetAppHostOutput());
        output.WriteLine(resourceOutput);
    }

    [Fact]
    [Trait("Category", "Integration")]
    public async Task TableHttpOptIn_RejectsUnoptedAndMismatched_AndAllowsMatchingEndpoint()
    {
        var resourceOutput = await fixture.RunResourceAsync("test-emulator-table-http-opt-in");

        output.WriteLine(fixture.GetAppHostOutput());
        output.WriteLine(resourceOutput);
    }
}