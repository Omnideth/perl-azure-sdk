use v5.36;

use FindBin qw($Bin);
use lib "$Bin/../../../src/lib";

use Socket qw(getaddrinfo);
use Test::More;

use Azure::SDK::Storage::Tables;
use Azure::SDK::Storage::Tables::ConnectionString;
use Azure::SDK::Storage::Tables::Entity;

plan skip_all => 'Run as the test-emulator-table-http-opt-in Aspire resource.'
    unless $ENV{ASPIRE_INTEGRATION_TESTS};

my $connection_string = $ENV{TABLES_CONNECTIONSTRING}
    // $ENV{'ConnectionStrings__tables'};
die "Aspire did not inject a Table connection string\n"
    unless defined $connection_string && length $connection_string;

my ($err) = getaddrinfo('azurite.localhost', 80);
plan skip_all => "azurite.localhost does not resolve on this host ($err)"
    if $err;

my $parsed = Azure::SDK::Storage::Tables::ConnectionString->parse($connection_string);
my $non_loopback_endpoint = $parsed->table_endpoint;
$non_loopback_endpoint =~ s{\Ahttp://(?:127\.0\.0\.1|localhost|\[::1\])(?=:)}{http://azurite.localhost}i;

my $non_loopback_cs = $connection_string;
$non_loopback_cs =~ s{TableEndpoint=http://(?:127\.0\.0\.1|localhost|\[::1\])(?=:)}{TableEndpoint=http://azurite.localhost}i;

my ($raw_key) = $connection_string =~ /AccountKey=([^;]+)/i;
my $derived_http_cs = "DefaultEndpointsProtocol=http;AccountName=devstoreaccount1;AccountKey=$raw_key";

eval { Azure::SDK::Storage::Tables->new(connection_string => $derived_http_cs) };
like($@, qr/Table endpoint must use HTTPS outside loopback/, 'derived DefaultEndpointsProtocol=http rejected');
unlike("$@", qr/\Q$raw_key\E/, 'derived HTTP rejection does not disclose AccountKey');

eval { Azure::SDK::Storage::Tables->new(connection_string => $non_loopback_cs) };
like($@, qr/Table endpoint must use HTTPS outside loopback/, 'unopted non-loopback HTTP rejected');
unlike("$@", qr/\Q$raw_key\E/, 'unopted non-loopback rejection does not disclose AccountKey');

my $wrong_port_endpoint = $non_loopback_endpoint;
$wrong_port_endpoint =~ s{:(\d+)(?=/)}{':' . ($1 + 1)}e;
for my $case (
    [ 'path mismatch', "$non_loopback_endpoint/wrong" ],
    [ 'port mismatch', $wrong_port_endpoint ],
    [ 'host mismatch', 'http://other.localhost:10002/devstoreaccount1' ],
) {
    my ($label, $candidate) = $case->@*;
    eval {
        Azure::SDK::Storage::Tables->new(
            connection_string   => $non_loopback_cs,
            allow_http_endpoint => $candidate,
        );
    };
    like($@, qr/unless it matches allow_http_endpoint/, "$label rejected");
    unlike("$@", qr/\Q$raw_key\E/, "$label rejection does not disclose AccountKey");
}

for my $bad_opt (
    'https://azurite.localhost:10002/devstoreaccount1',
    'http://user:pass@azurite.localhost:10002/devstoreaccount1',
    'http://azurite.localhost:10002/devstoreaccount1?sig=x',
) {
    eval {
        Azure::SDK::Storage::Tables->new(
            connection_string   => $non_loopback_cs,
            allow_http_endpoint => $bad_opt,
        );
    };
    like($@, qr/allow_http_endpoint must be an absolute http URI/, "malformed opt-in rejected: $bad_opt");
}

eval {
    Azure::SDK::Storage::Tables->new(
        connection_string   => "TableEndpoint=$non_loopback_endpoint;SharedAccessSignature=sp=r&sig=synthetic",
        allow_http_endpoint => $non_loopback_endpoint,
    );
};
like($@, qr/allow_http_endpoint is only supported for Shared Key/, 'SAS connection string rejects allow_http_endpoint');

my $client = Azure::SDK::Storage::Tables->new(
    connection_string   => $non_loopback_cs,
    allow_http_endpoint => $non_loopback_endpoint,
);
is($client->uri->endpoint, $non_loopback_endpoint, 'client uses opted-in non-loopback HTTP endpoint');

my $table = 'HttpOptIn' . time . $$;
my $cleanup_needed = 0;

END {
    if ($cleanup_needed) {
        my $cleaned = eval { $client->delete_table($table, if_exists => 1); 1 };
        warn "Table cleanup failed for $table\n" unless $cleaned;
    }
}

my $created = $client->create_table($table);
is($created->status, 204, 'opted-in non-loopback HTTP creates table on Azurite');
$cleanup_needed = 1;

my $entity = Azure::SDK::Storage::Tables::Entity->new(
    partition_key => 'probe',
    row_key       => '001',
    properties    => { Name => 'NonLoopbackHttp' },
);
my $inserted = $client->insert_entity($table, $entity);
ok(defined $inserted->etag && length $inserted->etag, 'opted-in non-loopback HTTP inserts entity on Azurite');

my $retrieved = $client->get_entity($table, 'probe', '001');
is($retrieved->properties->{Name}, 'NonLoopbackHttp', 'opted-in non-loopback HTTP retrieves entity from Azurite');

my $deleted = $client->delete_table($table);
is($deleted->status, 204, 'opted-in non-loopback HTTP deletes table on Azurite');
$cleanup_needed = 0;

done_testing();
