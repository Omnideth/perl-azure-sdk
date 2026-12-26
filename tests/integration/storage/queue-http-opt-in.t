use v5.36;

use FindBin qw($Bin);
use lib "$Bin/../../../src/lib";

use Socket qw(getaddrinfo);
use Test::More;

use Azure::SDK::Storage::Queues;
use Azure::SDK::Storage::Queues::ConnectionString;

plan skip_all => 'Run as the test-emulator-queue-http-opt-in Aspire resource.'
    unless $ENV{ASPIRE_INTEGRATION_TESTS};

my $connection_string = $ENV{QUEUES_CONNECTIONSTRING}
    // $ENV{'ConnectionStrings__queues'};
die "Aspire did not inject a Queue connection string\n"
    unless defined $connection_string && length $connection_string;

my ($err) = getaddrinfo('azurite.localhost', 80);
plan skip_all => "azurite.localhost does not resolve on this host ($err)"
    if $err;

my $parsed = Azure::SDK::Storage::Queues::ConnectionString->parse($connection_string);
my $non_loopback_endpoint = $parsed->queue_endpoint;
$non_loopback_endpoint =~ s{\Ahttp://(?:127\.0\.0\.1|localhost|\[::1\])(?=:)}{http://azurite.localhost}i;

my $non_loopback_cs = $connection_string;
$non_loopback_cs =~ s{QueueEndpoint=http://(?:127\.0\.0\.1|localhost|\[::1\])(?=:)}{QueueEndpoint=http://azurite.localhost}i;

my ($raw_key) = $connection_string =~ /AccountKey=([^;]+)/i;
my $derived_http_cs = "DefaultEndpointsProtocol=http;AccountName=devstoreaccount1;AccountKey=$raw_key";

eval { Azure::SDK::Storage::Queues->new(connection_string => $derived_http_cs) };
like($@, qr/Queue endpoint must use HTTPS outside loopback/, 'derived DefaultEndpointsProtocol=http rejected');
unlike("$@", qr/\Q$raw_key\E/, 'derived HTTP rejection does not disclose AccountKey');

eval { Azure::SDK::Storage::Queues->new(connection_string => $non_loopback_cs) };
like($@, qr/Queue endpoint must use HTTPS outside loopback/, 'unopted non-loopback HTTP rejected');
unlike("$@", qr/\Q$raw_key\E/, 'unopted non-loopback rejection does not disclose AccountKey');

my $wrong_port_endpoint = $non_loopback_endpoint;
$wrong_port_endpoint =~ s{:(\d+)(?=/)}{':' . ($1 + 1)}e;
for my $case (
    [ 'path mismatch', "$non_loopback_endpoint/wrong" ],
    [ 'port mismatch', $wrong_port_endpoint ],
    [ 'host mismatch', 'http://other.localhost:10001/devstoreaccount1' ],
) {
    my ($label, $candidate) = $case->@*;
    eval {
        Azure::SDK::Storage::Queues->new(
            connection_string   => $non_loopback_cs,
            allow_http_endpoint => $candidate,
        );
    };
    like($@, qr/unless it matches allow_http_endpoint/, "$label rejected");
    unlike("$@", qr/\Q$raw_key\E/, "$label rejection does not disclose AccountKey");
}

for my $bad_opt (
    'https://azurite.localhost:10001/devstoreaccount1',
    'http://user:pass@azurite.localhost:10001/devstoreaccount1',
    'http://azurite.localhost:10001/devstoreaccount1?sig=x',
) {
    eval {
        Azure::SDK::Storage::Queues->new(
            connection_string   => $non_loopback_cs,
            allow_http_endpoint => $bad_opt,
        );
    };
    like($@, qr/allow_http_endpoint must be an absolute http URI/, "malformed opt-in rejected: $bad_opt");
}

eval {
    Azure::SDK::Storage::Queues->new(
        connection_string   => "QueueEndpoint=$non_loopback_endpoint;SharedAccessSignature=sp=r&sig=synthetic",
        allow_http_endpoint => $non_loopback_endpoint,
    );
};
like($@, qr/allow_http_endpoint is only supported for Shared Key/, 'SAS connection string rejects allow_http_endpoint');

my $client = Azure::SDK::Storage::Queues->new(
    connection_string   => $non_loopback_cs,
    allow_http_endpoint => $non_loopback_endpoint,
);
is($client->uri->endpoint, $non_loopback_endpoint, 'client uses opted-in non-loopback HTTP endpoint');

my $queue = join '-', 'queue-http-optin', time, $$;
my $text = "non-loopback http opt-in $$";
my $cleanup_needed = 0;

END {
    if ($cleanup_needed) {
        my $cleaned = eval { $client->delete_queue($queue, if_exists => 1); 1 };
        warn "Queue cleanup failed for $queue\n" unless $cleaned;
    }
}

my $created = $client->create_queue($queue);
is($created->status, 201, 'opted-in non-loopback HTTP creates queue on Azurite');
$cleanup_needed = 1;

my $sent = $client->send_message($queue, $text);
ok(defined $sent->message_id && length $sent->message_id, 'opted-in non-loopback HTTP sends message to Azurite');

my $peeked = $client->peek_messages($queue, max_messages => 1);
is(scalar $peeked->@*, 1, 'opted-in non-loopback HTTP peeks message from Azurite');
is($peeked->[0]->message_text, $text, 'opted-in non-loopback HTTP preserves message text');

my $deleted = $client->delete_queue($queue);
is($deleted->status, 204, 'opted-in non-loopback HTTP deletes queue on Azurite');
$cleanup_needed = 0;

done_testing();
