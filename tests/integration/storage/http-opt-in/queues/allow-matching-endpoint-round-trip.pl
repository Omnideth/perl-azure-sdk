use v5.36;

use FindBin qw($Bin);
use lib "$Bin/..", "$Bin/../../../../../src/lib";

use Azure::SDK::Storage::Queues;
use HttpOptInTestSupport qw(load_http_opt_in_env);

my $ctx = load_http_opt_in_env();

my $client = Azure::SDK::Storage::Queues->new(
    connection_string   => $ctx->{connection_string},
    allow_http_endpoint => $ctx->{allow_http_endpoint},
);
die "Unexpected Queue endpoint: " . $client->uri->endpoint . "\n"
    unless $client->uri->endpoint eq $ctx->{allow_http_endpoint};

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
die "Unexpected create_queue status: " . $created->status . "\n"
    unless $created->status == 201;
$cleanup_needed = 1;

my $sent = $client->send_message($queue, $text);
die "send_message did not return a message_id\n"
    unless defined $sent->message_id && length $sent->message_id;

my $peeked = $client->peek_messages($queue, max_messages => 1);
die "Expected 1 peeked message, got " . scalar($peeked->@*) . "\n"
    unless scalar($peeked->@*) == 1;
die "Peeked message text mismatch\n"
    unless $peeked->[0]->message_text eq $text;

my $deleted = $client->delete_queue($queue);
die "Unexpected delete_queue status: " . $deleted->status . "\n"
    unless $deleted->status == 204;
$cleanup_needed = 0;

print "queue-http-opt-in=ok queue=$queue\n";
