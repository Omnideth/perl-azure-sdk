use v5.36;

use FindBin qw($Bin);
use lib "$Bin/../../../src/lib";

use Test::More;

use Azure::SDK::Storage::Tables;
use Azure::SDK::Storage::Tables::Entity;
use Azure::SDK::Storage::Tables::EntityProperty;
use Azure::SDK::Storage::Tables::Filter;
use Azure::SDK::Storage::Tables::Transaction;

plan skip_all => 'Run as the test-02-table-crud-and-txns Aspire resource.'
    unless $ENV{ASPIRE_INTEGRATION_TESTS};

my $connection_string = $ENV{TABLES_CONNECTIONSTRING}
    // $ENV{'ConnectionStrings__tables'};
die "Aspire did not inject a Table connection string\n"
    unless defined $connection_string && length $connection_string;

my $prefix = join '', 'Phase4Azurite', time, $$;
my @tables = map { $prefix . $_ } qw(A B);
my $client = Azure::SDK::Storage::Tables->new(
    connection_string => $connection_string,
);
my %cleanup_needed;

END {
    for my $table (keys %cleanup_needed) {
        my $cleaned = eval { $client->delete_table($table, if_exists => 1); 1 };
        warn "Table cleanup failed for $table\n" unless $cleaned;
    }
}

for my $table (@tables) {
    my $created = $client->create_table($table);
    $cleanup_needed{$table} = 1;
    ok(
        $created->status == 201 || $created->status == 204,
        "table $table created",
    );
}

is(
    $client->create_table($tables[0], if_not_exists => 1),
    undef,
    'idempotent create suppresses TableAlreadyExists',
);

my $pager = $client->list_tables_pager(
    filter      => "TableName ge '$tables[0]' and TableName le '$tables[1]'",
    max_results => 1,
);
is($pager->next_item->name, $tables[0], 'first table found through lazy listing');
ok(defined $pager->continuation_token, 'table listing returns a continuation token');
is($pager->next_item->name, $tables[1], 'continuation fetch returns second table');
is($pager->next_item, undef, 'filtered table listing is exhausted');

my $partition = "azurite-'partition";
my $first = Azure::SDK::Storage::Tables::Entity->new(
    partition_key => $partition,
    row_key       => '001',
    properties    => {
        Name       => 'Ada',
        Active     => Azure::SDK::Storage::Tables::EntityProperty->boolean(1),
        Count      => Azure::SDK::Storage::Tables::EntityProperty->int32(1),
        Sequence   => Azure::SDK::Storage::Tables::EntityProperty->int64('9223372036854775807'),
        CustomerId => Azure::SDK::Storage::Tables::EntityProperty->guid('c9da6455-213d-42c9-9a79-3e9149a57833'),
        Created    => Azure::SDK::Storage::Tables::EntityProperty->datetime('2026-08-25T12:34:56.1234567Z'),
        Payload    => Azure::SDK::Storage::Tables::EntityProperty->binary("\x00\xff"),
    },
);
my $second = Azure::SDK::Storage::Tables::Entity->new(
    partition_key => $partition,
    row_key       => '002',
    properties    => { Name => 'Grace' },
);

my $inserted = $client->insert_entity($tables[0], $first);
ok(defined $inserted->etag && length $inserted->etag, 'insert returns opaque entity ETag');
ok(defined $client->insert_entity($tables[0], $second), 'second entity inserted');
is(
    $client->insert_entity($tables[0], $first, if_not_exists => 1),
    undef,
    'idempotent insert suppresses EntityAlreadyExists',
);

my $retrieved = $client->get_entity($tables[0], $partition, '001');
is($retrieved->properties->{Name}, 'Ada', 'entity string round-trips');
is($retrieved->properties->{Sequence}, '9223372036854775807', 'entity Int64 round-trips losslessly');
is($retrieved->property_type('Sequence'), 'Edm.Int64', 'entity Int64 type round-trips');
is($retrieved->properties->{Payload}, "\x00\xff", 'entity binary round-trips');
ok(defined $retrieved->etag && length $retrieved->etag, 'get returns entity ETag');

my $replacement = Azure::SDK::Storage::Tables::Entity->new(
    partition_key => $partition,
    row_key       => '001',
    etag          => $retrieved->etag,
    properties    => { Name => 'Ada Lovelace', Replaced => 'yes' },
);
my $replaced = $client->replace_entity($tables[0], $replacement);
ok(defined $replaced->etag && $replaced->etag ne $retrieved->etag, 'replace refreshes ETag');
my $after_replace = $client->get_entity($tables[0], $partition, '001');
is($after_replace->properties->{Name}, 'Ada Lovelace', 'replace updates property');
ok(!exists $after_replace->properties->{Count}, 'replace removes omitted property');

eval { $client->replace_entity($tables[0], $replacement) };
my $stale_error = $@;
isa_ok($stale_error, 'Azure::SDK::Core::Error');
is($stale_error->status, 412, 'stale ETag fails with precondition status');
is($stale_error->code, 'UpdateConditionNotSatisfied', 'stale ETag error code preserved');

my $merge = Azure::SDK::Storage::Tables::Entity->new(
    partition_key => $partition,
    row_key       => '001',
    etag          => $after_replace->etag,
    properties    => { Merged => 'yes' },
);
my $merged = $client->merge_entity($tables[0], $merge);
ok(defined $merged->etag, 'merge returns refreshed ETag');
my $after_merge = $client->get_entity($tables[0], $partition, '001');
is($after_merge->properties->{Name}, 'Ada Lovelace', 'merge preserves existing property');
is($after_merge->properties->{Merged}, 'yes', 'merge adds supplied property');

my $entity_filter = Azure::SDK::Storage::Tables::Filter->new(
    expression => 'PartitionKey eq @partition',
    parameters => { partition => $partition },
);
my $entity_pager = $client->query_entities_pager(
    $tables[0],
    filter      => $entity_filter,
    select      => [qw(Name Merged)],
    max_results => 1,
);
is($entity_pager->next_item->row_key, '001', 'first entity found through bound filter');
ok(defined $entity_pager->continuation_token, 'entity query returns paired continuation');
is($entity_pager->next_item->row_key, '002', 'entity continuation returns second row');
is($entity_pager->next_item, undef, 'entity query is exhausted');

my $transaction = Azure::SDK::Storage::Tables::Transaction->new
    ->insert(Azure::SDK::Storage::Tables::Entity->new(
        partition_key => $partition,
        row_key       => '003',
        properties    => { Name => 'Batch first' },
    ))
    ->insert(Azure::SDK::Storage::Tables::Entity->new(
        partition_key => $partition,
        row_key       => '004',
        properties    => { Name => 'Batch second' },
    ));
my $transaction_result = $client->submit_transaction($tables[0], $transaction);
is($transaction_result->count, 2, 'transaction returns one result per operation');
is_deeply(
    [map { $_->status } $transaction_result->items->@*],
    [204, 204],
    'transaction inner operations succeed',
);
is(
    $client->get_entity($tables[0], $partition, '003')->properties->{Name},
    'Batch first',
    'transaction commits all operations',
);

my $rollback = Azure::SDK::Storage::Tables::Transaction->new
    ->insert(Azure::SDK::Storage::Tables::Entity->new(
        partition_key => $partition,
        row_key       => '005',
        properties    => { Name => 'Must roll back' },
    ))
    ->insert(Azure::SDK::Storage::Tables::Entity->new(
        partition_key => $partition,
        row_key       => '003',
        properties    => { Name => 'Conflict' },
    ));
eval { $client->submit_transaction($tables[0], $rollback) };
my $transaction_error = $@;
isa_ok($transaction_error, 'Azure::SDK::Storage::Tables::TransactionError');
is($transaction_error->status, 409, 'transaction exposes failed inner status');
is($transaction_error->code, 'EntityAlreadyExists', 'transaction exposes failed inner code');
is($transaction_error->operation_index, 1, 'transaction exposes failed operation index');
eval { $client->get_entity($tables[0], $partition, '005') };
my $rollback_error = $@;
isa_ok($rollback_error, 'Azure::SDK::Core::Error');
is($rollback_error->status, 404, 'failed transaction rolls back prior operations');

is(
    $client->delete_entity(
        $tables[0],
        $partition,
        '001',
        if_match => $after_merge->etag,
    )->status,
    204,
    'conditional entity delete succeeds',
);
is(
    $client->delete_entity($tables[0], $partition, '002', if_match => '*')->status,
    204,
    'unconditional entity delete is explicit',
);
is(
    $client->delete_entity(
        $tables[0],
        $partition,
        '002',
        if_match => '*',
        if_exists => 1,
    ),
    undef,
    'idempotent entity delete suppresses missing entity',
);
for my $row (qw(003 004)) {
    is(
        $client->delete_entity($tables[0], $partition, $row, if_match => '*')->status,
        204,
        "transaction row $row deleted",
    );
}

for my $table (@tables) {
    is($client->delete_table($table)->status, 204, "table $table deletion accepted");
    delete $cleanup_needed{$table};
    is(
        $client->delete_table("${table}Missing", if_exists => 1),
        undef,
        "idempotent delete suppresses a never-created table for $table",
    );
}

done_testing();