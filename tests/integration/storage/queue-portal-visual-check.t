use v5.36;

use FindBin qw($Bin);
use lib "$Bin/../../../src/lib";
use Test::More;
use Scalar::Util qw(blessed);
use Azure::SDK::Storage::Queues;
use Azure::SDK::Core::ClientOptions;

plan skip_all => 'Run as the manual test-04-portal-visual-check resource.'
    unless $ENV{ASPIRE_INTEGRATION_TESTS};
die "Queue visual check requires live mode\n"
    unless ($ENV{AZURE_SDK_TEST_MODE} // '') eq 'live';

my $connection_string = $ENV{QUEUES_CONNECTIONSTRING};
$connection_string = $ENV{'ConnectionStrings__queues'}
    unless defined $connection_string && length $connection_string;
die "Aspire did not inject a Queue connection string\n"
    unless defined $connection_string && length $connection_string;

my $client = Azure::SDK::Storage::Queues->new(
    connection_string => $connection_string,
    options => Azure::SDK::Core::ClientOptions->new(max_retries => 0),
);
my $connection = $client->connection;
die "Queue visual check requires perlsdklivetest Shared Key and its public HTTPS Queue endpoint\n"
    unless lc($connection->account_name // '') eq 'perlsdklivetest'
    && $connection->credential->isa('Azure::SDK::Core::Credential::SharedKey')
    && $connection->queue_endpoint =~ m{\Ahttps://perlsdklivetest\.queue\.core\.windows\.net(?::443)?/?\z}i;

my $queue = join '-', 'perl-sdk-visual-queue', time, $$;
my $message = 'Perl Azure SDK Queue visual verification';
print "Retained queue: $queue\nExpected message: $message\n";

my $completed = eval {
    my $created = $client->create_queue($queue);
    ok($created->status == 201 || $created->status == 204, 'visual queue created');
    my $sent = $client->send_message($queue, $message, message_ttl => -1, visibility_timeout => 0);
    ok(defined $sent->message_id && length $sent->message_id, 'visual message has an ID');
    is($client->get_queue_properties($queue)->approximate_message_count, 1, 'one retained message');
    my $peeked = $client->peek_messages($queue, max_messages => 1);
    is(scalar $peeked->@*, 1, 'retained message visible');
    is($peeked->[0]->message_text, $message, 'visual message text round-trips');
    is($peeked->[0]->dequeue_count, 0, 'peek leaves message unconsumed');
    1;
};
unless ($completed) {
    my $error = $@;
    die $error->to_string . "\n" if blessed($error) && $error->isa('Azure::SDK::Core::Error');
    die $error;
}
done_testing();
