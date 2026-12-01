use v5.36;

use FindBin qw($Bin);
use lib "$Bin/../../../src/lib";

use Test::More;

use Azure::SDK::Storage::Queues;

plan skip_all => 'Run as the test-02-queue-crud-and-messages Aspire resource.'
    unless $ENV{ASPIRE_INTEGRATION_TESTS};

my $connection_string = $ENV{QUEUES_CONNECTIONSTRING}
    // $ENV{'ConnectionStrings__queues'};
die "Aspire did not inject a Queue connection string\n"
    unless defined $connection_string && length $connection_string;

my $queue = join '-', 'phase4-azurite', time, $$;
my $client = Azure::SDK::Storage::Queues->new(
    connection_string => $connection_string,
);
my $cleanup_needed = 0;

END {
    if ($cleanup_needed) {
        my $cleaned = eval { $client->delete_queue($queue, if_exists => 1); 1 };
        warn "Queue cleanup failed for $queue\n" unless $cleaned;
    }
}

my $created = $client->create_queue(
    $queue,
    metadata => { Purpose => 'phase4-azurite-test' },
);
$cleanup_needed = 1;
ok($created->status == 201 || $created->status == 204, 'queue created');

my $initial_properties = $client->get_queue_properties($queue);
is_deeply(
    $initial_properties->metadata,
    { purpose => 'phase4-azurite-test' },
    'queue properties return creation metadata',
);
is($initial_properties->approximate_message_count, 0, 'new queue reports no messages');

is(
    $client->set_queue_metadata($queue, { state => 'ready' })->status,
    204,
    'queue metadata replaced',
);
my $replaced_properties = $client->get_queue_properties($queue);
is_deeply(
    $replaced_properties->metadata,
    { state => 'ready' },
    'metadata replacement removes old values',
);
is($replaced_properties->approximate_message_count, 0, 'metadata update preserves queue state');

is($client->set_queue_metadata($queue, {})->status, 204, 'empty metadata update succeeds');
is_deeply(
    $client->get_queue_properties($queue)->metadata,
    {},
    'empty metadata update clears all values',
);
is(
    $client->set_queue_metadata($queue, { Purpose => 'phase4-azurite-test' })->status,
    204,
    'listing metadata restored',
);

my $pager = $client->list_queues_pager(
    prefix           => $queue,
    max_results      => 1,
    include_metadata => 1,
);
my $listed = $pager->next_item;
is($listed->name, $queue, 'queue found through lazy listing');
is($listed->metadata->{purpose}, 'phase4-azurite-test', 'queue metadata round-trips');

my $first_text = "first <message> & \x{e5} $$";
my $second_text = "second message $$";
my $first_sent = $client->send_message($queue, $first_text);
my $second_sent = $client->send_message($queue, $second_text);
ok(defined $first_sent->message_id && length $first_sent->message_id, 'first send returns message id');
ok(defined $first_sent->pop_receipt && length $first_sent->pop_receipt, 'first send returns pop receipt');
ok(defined $second_sent->message_id && length $second_sent->message_id, 'second send returns message id');
cmp_ok(
    $client->get_queue_properties($queue)->approximate_message_count,
    '>=',
    2,
    'queue properties report both visible messages',
);

my $peeked = $client->peek_messages($queue, max_messages => 2);
is(scalar $peeked->@*, 2, 'peek sees both visible messages');
is_deeply(
    [ sort map { $_->message_text } $peeked->@* ],
    [ sort ($first_text, $second_text) ],
    'peek preserves UTF-8 and XML metacharacters',
);
ok(!defined $peeked->[0]->pop_receipt, 'peek does not manufacture a pop receipt');

my $received = $client->receive_messages(
    $queue,
    max_messages       => 2,
    visibility_timeout => 30,
);
is(scalar $received->@*, 2, 'receive leases both messages');
my ($first) = grep { $_->message_text eq $first_text } $received->@*;
my ($second) = grep { $_->message_text eq $second_text } $received->@*;
ok(defined $first && defined $first->pop_receipt, 'first receive returns pop receipt');
ok(defined $second && defined $second->pop_receipt, 'second receive returns pop receipt');
ok($first->dequeue_count >= 1, 'receive reports dequeue count');

my $updated_text = "updated & ready $$";
my $updated = $client->update_message(
    $queue,
    $first->message_id,
    $first->pop_receipt,
    visibility_timeout => 30,
    message_text       => $updated_text,
);
ok(defined $updated->pop_receipt && length $updated->pop_receipt, 'update returns replacement receipt');
is($updated->message_text, $updated_text, 'update result carries replacement text');

is(
    $client->delete_message($queue, $updated->message_id, $updated->pop_receipt)->status,
    204,
    'updated message deleted with replacement receipt',
);
is(
    $client->delete_message($queue, $second->message_id, $second->pop_receipt)->status,
    204,
    'second message deleted with receive receipt',
);
is(scalar $client->peek_messages($queue, max_messages => 1)->@*, 0, 'queue empty after deletes');

$client->send_message($queue, 'clear-me');
is($client->clear_messages($queue)->status, 204, 'clear messages succeeds');
is(scalar $client->peek_messages($queue, max_messages => 1)->@*, 0, 'clear removes remaining messages');

my $deleted = $client->delete_queue($queue);
is($deleted->status, 204, 'queue deleted');
$cleanup_needed = 0;

done_testing();