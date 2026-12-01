use v5.36;

use FindBin qw($Bin);
use lib $Bin, "$Bin/../../../src/lib";

use Test::More;
use Scalar::Util qw(blessed);

use SasTestSupport qw(
    assert_keyless_environment assert_sas_redacted issue_account_sas issue_service_sas
    run_keyless_child sas_error_status
);

use Azure::SDK::Core::ClientOptions;
use Azure::SDK::Core::Credential::Sas;
use Azure::SDK::Storage::Tables;
use Azure::SDK::Storage::Tables::ConnectionString;
use Azure::SDK::Storage::Tables::Entity;
use Azure::SDK::Storage::Tables::Filter;
use Azure::SDK::Storage::Tables::Transaction;

if ($ENV{AZURE_SDK_SAS_CHILD}) {
    my $step = 'setup';
    my $success = eval {
        assert_keyless_environment();
        my @input = map { scalar <STDIN> } 1 .. 16;
        die 'Missing SAS input' if grep { !defined $_ } @input;
        chomp @input;
        my ($endpoint, $token, $table, $expired, $tampered, $wrong_service,
            $not_started, $https_only, $full_token, $prefix, $service_table, $service_token,
            $service_read, $service_wrong, $service_tampered, $service_expired) = @input;
        my @logs;
        my $options = sub {
            Azure::SDK::Core::ClientOptions->new(logger => sub ($line) { push @logs, $line });
        };

        $step = 'read_only';
        for my $input (
            {
                endpoint => $endpoint,
                credential => Azure::SDK::Core::Credential::Sas->new(token => $token),
            },
            { endpoint => "$endpoint?$token" },
            { connection_string => "TableEndpoint=$endpoint;SharedAccessSignature=$token" },
        ) {
            my $client = Azure::SDK::Storage::Tables->new($input->%*, options => $options->());
            my $entity = $client->get_entity($table, 'sas', '001');
            die 'SAS read returned the wrong entity'
                unless $entity->properties->{Name} eq 'sas-only-entity';

            eval { $client->insert_entity($table, Azure::SDK::Storage::Tables::Entity->new(
                partition_key => 'sas',
                row_key       => '002',
                properties    => { Name => 'not-authorized' },
            )) };
            my $error = $@;
            die 'Read-only SAS inserted an entity' unless sas_error_status($error) == 403;
            assert_sas_redacted($error, $token);
        }

        $step = 'invalid_tokens';
        for my $case (
            ['expired', $expired],
            ['tampered', $tampered],
            ['wrong-service', $wrong_service],
            ['not-started', $not_started],
            ($ENV{AZURE_SDK_TEST_MODE} // 'emulator') eq 'live' ? () : (['https-only', $https_only]),
        ) {
            my $client = Azure::SDK::Storage::Tables->new(
                endpoint   => $endpoint,
                credential => Azure::SDK::Core::Credential::Sas->new(token => $case->[1]),
                options    => $options->(),
            );
            eval { $client->get_entity($table, 'sas', '001') };
            my $error = $@;
            die "Invalid SAS $case->[0] not denied" unless sas_error_status($error) == 403;
            assert_sas_redacted($error, $case->[1]);
        }

        if (($ENV{AZURE_SDK_TEST_MODE} // 'emulator') eq 'live') {
            $step = 'https_only';
            my $client = Azure::SDK::Storage::Tables->new(
                endpoint => $endpoint,
                credential => Azure::SDK::Core::Credential::Sas->new(token => $https_only),
                options => $options->(),
            );
            die 'HTTPS-only SAS read returned the wrong entity'
                unless $client->get_entity($table, 'sas', '001')->properties->{Name}
                    eq 'sas-only-entity';
        }

        my $entity = sub ($row_key, %args) {
            Azure::SDK::Storage::Tables::Entity->new(
                partition_key => 'sas', row_key => $row_key, %args,
            );
        };
        my $filter = Azure::SDK::Storage::Tables::Filter->new(
            expression => 'PartitionKey eq @partition',
            parameters => { partition => 'sas' },
        );
        my $index = 0;
        for my $input (
            {
                endpoint => $endpoint,
                credential => Azure::SDK::Core::Credential::Sas->new(token => $full_token),
            },
            { endpoint => "$endpoint?$full_token" },
            { connection_string => "TableEndpoint=$endpoint;SharedAccessSignature=$full_token" },
        ) {
            my $client = Azure::SDK::Storage::Tables->new($input->%*, options => $options->());
            my $name = $prefix . ++$index;

            $step = 'create_table';
            $client->create_table($name);
            die 'SAS table create was not idempotent'
                if defined $client->create_table($name, if_not_exists => 1);
            $step = 'list_tables_pager';
            my $listed = $client->list_tables_pager(
                filter => "TableName eq '$name'", max_results => 1,
            )->next_item;
            die 'SAS table listing returned the wrong table'
                unless defined $listed && $listed->name eq $name;
            $step = 'list_all_tables';
            die 'SAS full table listing omitted the table'
                unless grep { $_->name eq $name }
                    $client->list_all_tables(filter => "TableName eq '$name'")->@*;
            $step = 'insert_entity';
            my $first = $entity->('001', properties => { Name => 'first' });
            $client->insert_entity($name, $first);
            $client->insert_entity($name, $entity->('002', properties => { Name => 'second' }));
            die 'SAS entity insert was not idempotent'
                if defined $client->insert_entity($name, $first, if_not_exists => 1);
            $step = 'get_entity';
            my $retrieved = $client->get_entity($name, 'sas', '001');
            $step = 'replace_entity';
            my $replaced = $client->replace_entity($name, $entity->(
                '001', etag => $retrieved->etag, properties => { Name => 'replaced' },
            ));
            $step = 'merge_entity';
            $client->merge_entity($name, $entity->(
                '001', etag => $replaced->etag, properties => { Merged => 'yes' },
            ));
            my $merged = $client->get_entity($name, 'sas', '001');
            die 'SAS entity updates were not applied'
                unless $merged->properties->{Name} eq 'replaced'
                    && $merged->properties->{Merged} eq 'yes';
            $step = 'query_entities_pager';
            my $pager = $client->query_entities_pager(
                $name, filter => $filter, select => ['Name'], max_results => 1,
            );
            die 'SAS entity query did not follow continuation'
                unless $pager->next_item->row_key eq '001'
                    && $pager->next_item->row_key eq '002';
            $step = 'list_all_entities';
            die 'SAS full entity listing returned the wrong count'
                unless $client->list_all_entities($name, filter => $filter)->@* == 2;
            $step = 'submit_transaction';
            my $result = $client->submit_transaction($name,
                Azure::SDK::Storage::Tables::Transaction->new
                    ->insert($entity->('003', properties => { Name => 'batch first' }))
                    ->insert($entity->('004', properties => { Name => 'batch second' })));
            die 'SAS transaction returned the wrong result count' unless $result->count == 2;
            die 'SAS transaction did not commit'
                unless $client->get_entity($name, 'sas', '004')->properties->{Name} eq 'batch second';
            $step = 'delete_entity';
            $client->delete_entity($name, 'sas', '001', if_match => $merged->etag);
            $client->delete_entity($name, 'sas', $_, if_match => '*') for qw(002 003 004);
            die 'SAS missing-entity delete was not idempotent'
                if defined $client->delete_entity($name, 'sas', '002', if_match => '*', if_exists => 1);
            $step = 'delete_table';
            die 'SAS table delete returned the wrong status'
                unless $client->delete_table($name)->status == 204;
            $step = 'delete_missing_table';
            die 'SAS missing-table delete was not ignored'
                if defined $client->delete_table("${name}Missing", if_exists => 1);
        }

        my $service_index = 0;
        for my $input (
            {
                endpoint => $endpoint,
                credential => Azure::SDK::Core::Credential::Sas->new(token => $service_token),
            },
            { endpoint => "$endpoint?$service_token" },
            { connection_string => "TableEndpoint=$endpoint;SharedAccessSignature=$service_token" },
        ) {
            my $client = Azure::SDK::Storage::Tables->new($input->%*, options => $options->());
            my $partition = 'svc' . ++$service_index;
            my $row = sub ($row_key, %args) {
                Azure::SDK::Storage::Tables::Entity->new(
                    partition_key => $partition, row_key => $row_key, %args,
                );
            };

            $step = 'service_insert_entity';
            $client->insert_entity($service_table, $row->('001', properties => { Name => 'first' }));
            $step = 'service_get_entity';
            my $retrieved = $client->get_entity($service_table, $partition, '001');
            $step = 'service_replace_entity';
            my $replaced = $client->replace_entity($service_table, $row->(
                '001', etag => $retrieved->etag, properties => { Name => 'replaced' },
            ));
            $step = 'service_merge_entity';
            $client->merge_entity($service_table, $row->(
                '001', etag => $replaced->etag, properties => { Merged => 'yes' },
            ));
            $client->insert_entity($service_table, $row->('002', properties => { Name => 'second' }));
            # Azurite signs Table SAS against the request path, so $batch is live-only.
            if (($ENV{AZURE_SDK_TEST_MODE} // 'emulator') eq 'live') {
                $step = 'service_submit_transaction';
                my $result = $client->submit_transaction($service_table,
                    Azure::SDK::Storage::Tables::Transaction->new
                        ->insert($row->('003', properties => { Name => 'batch first' }))
                        ->insert($row->('004', properties => { Name => 'batch second' })));
                die 'Service SAS transaction returned the wrong result count'
                    unless $result->count == 2;
                die 'Service SAS transaction did not commit'
                    unless $client->get_entity($service_table, $partition, '004')
                        ->properties->{Name} eq 'batch second';
            }
            $step = 'service_query_entities_pager';
            my $pager = $client->query_entities_pager(
                $service_table,
                filter => Azure::SDK::Storage::Tables::Filter->new(
                    expression => 'PartitionKey eq @partition',
                    parameters => { partition => $partition },
                ),
                max_results => 1,
            );
            my @rows;
            while (defined(my $item = $pager->next_item)) {
                push @rows, $item->row_key;
            }
            my $expected_rows = ($ENV{AZURE_SDK_TEST_MODE} // 'emulator') eq 'live'
                ? '001 002 003 004' : '001 002';
            die 'Service SAS query returned the wrong rows' unless "@rows" eq $expected_rows;
            $step = 'service_delete_entity';
            $client->delete_entity($service_table, $partition, $_, if_match => '*') for @rows;
            $step = 'service_list_tables';
            eval { $client->list_tables(filter => "TableName eq '$service_table'") };
            my $error = $@;
            die 'Invalid SAS service-list-tables not denied' unless sas_error_status($error) == 403;
            assert_sas_redacted($error, $service_token);
        }

        $step = 'service_invalid_tokens';
        my $read_only = Azure::SDK::Storage::Tables->new(
            endpoint   => $endpoint,
            credential => Azure::SDK::Core::Credential::Sas->new(token => $service_read),
            options    => $options->(),
        );
        $read_only->query_entities($service_table, max_results => 1);
        eval { $read_only->insert_entity($service_table, Azure::SDK::Storage::Tables::Entity->new(
            partition_key => 'svc', row_key => 'denied', properties => { Name => 'no' },
        )) };
        my $read_only_error = $@;
        die 'Invalid SAS service-read-only not denied'
            unless sas_error_status($read_only_error) == 403;
        assert_sas_redacted($read_only_error, $service_read);
        for my $case (
            ['service-wrong-resource', $service_wrong],
            ['service-tampered', $service_tampered],
            ['service-expired', $service_expired],
        ) {
            my $client = Azure::SDK::Storage::Tables->new(
                endpoint   => $endpoint,
                credential => Azure::SDK::Core::Credential::Sas->new(token => $case->[1]),
                options    => $options->(),
            );
            eval { $client->query_entities($service_table, max_results => 1) };
            my $error = $@;
            die "Invalid SAS $case->[0] not denied" unless sas_error_status($error) == 403;
            assert_sas_redacted($error, $case->[1]);
        }

        $step = 'diagnostics';
        die 'SAS diagnostics were not captured' unless @logs;
        assert_sas_redacted(join("\n", @logs), @input[1, 3 .. 8, 11 .. 15]);
        1;
    };
    if (!$success) {
        my $status = sas_error_status($@);
        my $case = $@ =~ /\A(?:Invalid SAS ([a-z-]+) not denied|SAS (disclosure))/
            ? $1 // $2 : undef;
        print STDERR "SAS-only Table operation failed (HTTP $status"
            . (defined $case ? ", case $case" : '') . ", step $step)\n";
        exit 1;
    }
    exit 0;
}

plan skip_all => 'Run as the test-03-table-sas-auth Aspire resource.'
    unless $ENV{ASPIRE_INTEGRATION_TESTS};

my $connection_string = $ENV{TABLES_CONNECTIONSTRING}
    // $ENV{'ConnectionStrings__tables'};
die "Aspire did not inject a Table connection string\n"
    unless defined $connection_string && length $connection_string;

my $connection = Azure::SDK::Storage::Tables::ConnectionString->parse($connection_string);
my ($account_key) = $connection_string =~ /(?:\A|;)AccountKey=([^;]+)/i;
die "Aspire did not inject an account key\n" unless defined $account_key;

my $table = join '', 'SasTable', time, $$;
my $service_table = "${table}Svc";
my $matrix_prefix = join '', 'SasMatrix', time, $$;
my $owner = Azure::SDK::Storage::Tables->new(connection_string => $connection_string);
my $cleanup_needed = 0;
my $cleanup_table = sub ($name) {
    my $response = eval { $owner->delete_table($name, if_exists => 1) };
    my $error = $@;
    if ($error) {
        return 'deletion already in progress'
            if ($ENV{AZURE_SDK_TEST_MODE} // 'emulator') eq 'live'
            && blessed($error) && $error->isa('Azure::SDK::Core::Error')
            && ($error->status // 0) == 409
            && ($error->code // '') eq 'TableBeingDeleted';
        die $error;
    }
    die "Table cleanup returned an unexpected status\n"
        if defined $response && $response->status != 204;
    return defined $response ? 'deletion accepted' : 'already absent';
};

END {
    if ($cleanup_needed) {
        for my $name ($table, $service_table, map { "$matrix_prefix$_" } 1 .. 3) {
            my $state = eval { $cleanup_table->($name) };
            warn "Table SAS cleanup failed for $name\n" unless defined $state;
        }
    }
}

eval {
    $cleanup_needed = 1;
    $owner->create_table($table);
    $owner->create_table($service_table);
    $owner->insert_entity($table, Azure::SDK::Storage::Tables::Entity->new(
        partition_key => 'sas',
        row_key       => '001',
        properties    => { Name => 'sas-only-entity' },
    ));
    1;
} or do {
    my $status = sas_error_status($@);
    die "Table SAS setup failed (HTTP $status)\n";
};

my ($token) = issue_account_sas($connection->account_name, $account_key, 't');
my ($expired) = issue_account_sas($connection->account_name, $account_key, 't', -7200, -3600);
my ($wrong_service) = issue_account_sas($connection->account_name, $account_key, 'q');
my ($not_started) = issue_account_sas($connection->account_name, $account_key, 't', 3600, 7200);
my ($https_only) = issue_account_sas($connection->account_name, $account_key, 't', -300, 3600, 'https');
my ($full_token) = issue_account_sas(
    $connection->account_name, $account_key, 't', -300, 3600, 'https,http', 'rwdlacup', 'sco',
);
my $tampered = $token;
$tampered =~ s/(?<=&)sp=r(?=&)/sp=w/ or die "Unable to tamper SAS fixture\n";
my ($service_token) = issue_service_sas('t', $connection->account_name, $account_key,
    $service_table, 'raud');
my ($service_read) = issue_service_sas('t', $connection->account_name, $account_key,
    $service_table, 'r');
my ($service_wrong) = issue_service_sas('t', $connection->account_name, $account_key,
    $table, 'r');
my ($service_expired) = issue_service_sas('t', $connection->account_name, $account_key,
    $service_table, 'r', -7200, -3600);
my $service_tampered = $service_read;
$service_tampered =~ s/(?<=&)sp=r(?=&)/sp=a/ or die "Unable to tamper service SAS fixture\n";
my @tokens = ($token, $expired, $tampered, $wrong_service, $not_started, $https_only,
    $full_token, $service_token, $service_read, $service_wrong, $service_tampered,
    $service_expired);
my ($exit_code, $child_stdout, $child_stderr) = run_keyless_child(
    $connection->table_endpoint, $token, $table, $expired, $tampered, $wrong_service,
    $not_started, $https_only, $full_token, $matrix_prefix, $service_table, $service_token,
    $service_read, $service_wrong, $service_tampered, $service_expired,
);
ok($child_stdout eq '', 'SAS process writes no secret or diagnostic output');
is($exit_code, 0, 'Table account and service SAS operations and denials pass in a SAS-only child process') or do {
    my ($status, $case, $step) = $child_stderr =~ /\ASAS-only Table operation failed \(HTTP (\d+)(?:, case ([a-z-]+))?, step ([a-z_]+)\)\r?\n\z/;
    diag(defined $status
        ? "SAS child HTTP $status" . (defined $case ? ", case $case" : '') . ", step $step"
        : 'SAS child failed before reporting status');
};
ok(index($child_stderr, $account_key) < 0
    && !grep { index($child_stderr, $_) >= 0 }
        @tokens, map { /(?:\A|&)sig=([^&]+)/ } @tokens,
    'child errors do not disclose the SAS or account key');

my $cleanup_failed = 0;
for my $name ($table, $service_table, map { "$matrix_prefix$_" } 1 .. 3) {
    my $state = eval { $cleanup_table->($name) };
    ok(defined $state, "Table SAS cleanup for $name: " . ($state // 'failed'));
    $cleanup_failed = 1 unless defined $state;
}
$cleanup_needed = $cleanup_failed;

done_testing();