use v5.36;

use FindBin qw($Bin);
use lib "$Bin/..", "$Bin/../../../../../src/lib";

use Azure::SDK::Storage::Blobs;
use HttpOptInTestSupport qw(load_http_opt_in_env);

my $ctx = load_http_opt_in_env();

my $client = Azure::SDK::Storage::Blobs->new(
    connection_string   => $ctx->{connection_string},
    allow_http_endpoint => $ctx->{allow_http_endpoint},
);
die "Unexpected Blob endpoint: " . $client->uri->endpoint . "\n"
    unless $client->uri->endpoint eq $ctx->{allow_http_endpoint};

my $container = join '-', 'blob-http-optin', time, $$;
my $body = "non-loopback http opt-in $$\n";
my $cleanup_needed = 0;

END {
    if ($cleanup_needed) {
        my $cleaned = eval { $client->delete_container($container, if_exists => 1); 1 };
        warn "Blob cleanup failed for $container\n" unless $cleaned;
    }
}

my $created = $client->create_container($container);
die "Unexpected create_container status: " . $created->status . "\n"
    unless $created->status == 201;
$cleanup_needed = 1;

my $uploaded = $client->upload_blob($container, 'probe.txt', $body, content_type => 'text/plain');
die "Unexpected upload_blob status: " . $uploaded->status . "\n"
    unless $uploaded->status == 201;

my $downloaded = $client->download_blob($container, 'probe.txt');
die "Unexpected download_blob status: " . $downloaded->status . "\n"
    unless $downloaded->status == 200;
die "Downloaded blob body mismatch\n"
    unless $downloaded->body eq $body;

my $deleted = $client->delete_container($container);
die "Unexpected delete_container status: " . $deleted->status . "\n"
    unless $deleted->status == 202;
$cleanup_needed = 0;

print "blob-http-opt-in=ok container=$container\n";
