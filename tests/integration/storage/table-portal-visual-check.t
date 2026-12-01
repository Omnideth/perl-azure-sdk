use v5.36;

use FindBin qw($Bin);
use lib "$Bin/../../../src/lib";
use Test::More;
use Scalar::Util qw(blessed);
use Azure::SDK::Storage::Tables;
use Azure::SDK::Storage::Tables::Entity;
use Azure::SDK::Core::ClientOptions;

plan skip_all => 'Run as the manual test-04-portal-visual-check resource.'
    unless $ENV{ASPIRE_INTEGRATION_TESTS};
die "Table visual check requires live mode\n"
    unless ($ENV{AZURE_SDK_TEST_MODE} // '') eq 'live';

my $connection_string = $ENV{TABLES_CONNECTIONSTRING};
$connection_string = $ENV{'ConnectionStrings__tables'}
    unless defined $connection_string && length $connection_string;
die "Aspire did not inject a Table connection string\n"
    unless defined $connection_string && length $connection_string;

my $client = Azure::SDK::Storage::Tables->new(
    connection_string => $connection_string,
    options => Azure::SDK::Core::ClientOptions->new(max_retries => 0),
);
my $connection = $client->connection;
die "Table visual check requires perlsdklivetest Shared Key and its public HTTPS Table endpoint\n"
    unless lc($connection->account_name // '') eq 'perlsdklivetest'
    && $connection->credential->isa('Azure::SDK::Core::Credential::SharedKey')
    && $connection->table_endpoint =~ m{\Ahttps://perlsdklivetest\.table\.core\.windows\.net(?::443)?/?\z}i;

my $table = join '', 'PerlSdkVisualTable', time, $$;
my $message = 'Perl Azure SDK Table visual verification';
print "Retained table: $table\nPartitionKey: visual\nRowKey: 001\nExpected Message: $message\n";

my $completed = eval {
    my $created = $client->create_table($table);
    ok($created->status == 201 || $created->status == 204, 'visual table created');
    my $inserted = $client->insert_entity($table, Azure::SDK::Storage::Tables::Entity->new(
        partition_key => 'visual',
        row_key => '001',
        properties => { Message => $message },
    ));
    ok(defined $inserted->etag && length $inserted->etag, 'visual insert returns ETag');
    my $retrieved = $client->get_entity($table, 'visual', '001');
    is($retrieved->partition_key, 'visual', 'visual partition key round-trips');
    is($retrieved->row_key, '001', 'visual row key round-trips');
    is($retrieved->properties->{Message}, $message, 'visual Message round-trips');
    my $listed = $client->query_entities(
        $table,
        filter => "PartitionKey eq 'visual'",
        max_results => 2,
    );
    is(scalar $listed->items->@*, 1, 'exactly one retained entity');
    1;
};
unless ($completed) {
    my $error = $@;
    die $error->to_string . "\n" if blessed($error) && $error->isa('Azure::SDK::Core::Error');
    die $error;
}
done_testing();
