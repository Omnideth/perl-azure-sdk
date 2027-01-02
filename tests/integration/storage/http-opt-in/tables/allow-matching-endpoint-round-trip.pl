use v5.36;

use FindBin qw($Bin);
use lib "$Bin/..", "$Bin/../../../../../src/lib";

use Azure::SDK::Storage::Tables;
use Azure::SDK::Storage::Tables::Entity;
use HttpOptInTestSupport qw(load_http_opt_in_env);

my $ctx = load_http_opt_in_env();

my $client = Azure::SDK::Storage::Tables->new(
    connection_string   => $ctx->{connection_string},
    allow_http_endpoint => $ctx->{allow_http_endpoint},
);
die "Unexpected Table endpoint: " . $client->uri->endpoint . "\n"
    unless $client->uri->endpoint eq $ctx->{allow_http_endpoint};

my $table = 'HttpOptIn' . time . $$;
my $cleanup_needed = 0;

END {
    if ($cleanup_needed) {
        my $cleaned = eval { $client->delete_table($table, if_exists => 1); 1 };
        warn "Table cleanup failed for $table\n" unless $cleaned;
    }
}

my $created = $client->create_table($table);
die "Unexpected create_table status: " . $created->status . "\n"
    unless $created->status == 204;
$cleanup_needed = 1;

my $entity = Azure::SDK::Storage::Tables::Entity->new(
    partition_key => 'probe',
    row_key       => '001',
    properties    => { Name => 'NonLoopbackHttp' },
);
my $inserted = $client->insert_entity($table, $entity);
die "insert_entity did not return an etag\n"
    unless defined $inserted->etag && length $inserted->etag;

my $retrieved = $client->get_entity($table, 'probe', '001');
die "Retrieved entity property mismatch\n"
    unless ($retrieved->properties->{Name} // '') eq 'NonLoopbackHttp';

my $deleted = $client->delete_table($table);
die "Unexpected delete_table status: " . $deleted->status . "\n"
    unless $deleted->status == 204;
$cleanup_needed = 0;

print "table-http-opt-in=ok table=$table\n";
