use v5.36;

use FindBin qw($Bin);
use lib $Bin, "$Bin/../../../src/lib";

use Test::More;

use SasTestSupport qw(
    assert_keyless_environment assert_sas_redacted issue_account_sas issue_service_sas
    run_keyless_child sas_error_status
);

use Azure::SDK::Core::ClientOptions;
use Azure::SDK::Core::Credential::Sas;
use Azure::SDK::Storage::Queues;
use Azure::SDK::Storage::Queues::ConnectionString;

if ($ENV{AZURE_SDK_SAS_CHILD}) {
    my $step = 'setup';
    my $success = eval {
        assert_keyless_environment();
        my @input = map { scalar <STDIN> } 1 .. 16;
        die 'Missing SAS input' if grep { !defined $_ } @input;
        chomp @input;
        my ($endpoint, $token, $queue, $expired, $tampered, $wrong_service,
            $not_started, $https_only, $full_token, $prefix, $service_queue, $service_token,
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
            { connection_string => "QueueEndpoint=$endpoint;SharedAccessSignature=$token" },
        ) {
            my $client = Azure::SDK::Storage::Queues->new($input->%*, options => $options->());
            my $messages = $client->peek_messages($queue, max_messages => 1);
            die 'SAS peek returned the wrong message'
                unless $messages->@* == 1 && $messages->[0]->message_text eq 'sas-only-message';

            eval { $client->send_message($queue, 'not-authorized') };
            my $error = $@;
            die 'Read-only SAS sent a message' unless sas_error_status($error) == 403;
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
            my $client = Azure::SDK::Storage::Queues->new(
                endpoint   => $endpoint,
                credential => Azure::SDK::Core::Credential::Sas->new(token => $case->[1]),
                options    => $options->(),
            );
            eval { $client->peek_messages($queue, max_messages => 1) };
            my $error = $@;
            die "Invalid SAS $case->[0] not denied" unless sas_error_status($error) == 403;
            assert_sas_redacted($error, $case->[1]);
        }

        if (($ENV{AZURE_SDK_TEST_MODE} // 'emulator') eq 'live') {
            $step = 'https_only';
            my $client = Azure::SDK::Storage::Queues->new(
                endpoint   => $endpoint,
                credential => Azure::SDK::Core::Credential::Sas->new(token => $https_only),
                options    => $options->(),
            );
            my $messages = $client->peek_messages($queue, max_messages => 1);
            die 'HTTPS-only SAS peek returned the wrong message'
                unless $messages->@* == 1 && $messages->[0]->message_text eq 'sas-only-message';
        }

        my $index = 0;
        for my $input (
            {
                endpoint => $endpoint,
                credential => Azure::SDK::Core::Credential::Sas->new(token => $full_token),
            },
            { endpoint => "$endpoint?$full_token" },
            { connection_string => "QueueEndpoint=$endpoint;SharedAccessSignature=$full_token" },
        ) {
            my $client = Azure::SDK::Storage::Queues->new($input->%*, options => $options->());
            my $name = join '-', $prefix, ++$index;

            $step = 'create_queue';
            $client->create_queue($name, metadata => { Purpose => 'sas' });
            $step = 'get_queue_properties';
            die 'SAS queue properties lost metadata'
                unless ($client->get_queue_properties($name)->metadata->{purpose} // '') eq 'sas';
            $step = 'set_queue_metadata';
            $client->set_queue_metadata($name, { state => 'ready' });
            die 'SAS queue metadata was not replaced'
                unless ($client->get_queue_properties($name)->metadata->{state} // '') eq 'ready';
            $step = 'list_queues_pager';
            my $listed = $client->list_queues_pager(
                prefix => $name, max_results => 1, include_metadata => 1,
            )->next_item;
            die 'SAS queue listing returned the wrong queue'
                unless defined $listed && $listed->name eq $name
                    && ($listed->metadata->{state} // '') eq 'ready';
            $step = 'list_all_queues';
            die 'SAS full queue listing omitted the queue'
                unless grep { $_->name eq $name } $client->list_all_queues(prefix => $name)->@*;
            $step = 'send_message';
            $client->send_message($name, "first $index");
            $client->send_message($name, "second $index");
            $step = 'peek_messages';
            die 'SAS peek returned the wrong count'
                unless $client->peek_messages($name, max_messages => 2)->@* == 2;
            $step = 'receive_messages';
            my $received = $client->receive_messages(
                $name, max_messages => 2, visibility_timeout => 30,
            );
            my ($first) = grep { $_->message_text eq "first $index" } $received->@*;
            my ($second) = grep { $_->message_text eq "second $index" } $received->@*;
            die 'SAS receive returned the wrong messages' unless $first && $second;
            $step = 'update_message';
            my $updated = $client->update_message(
                $name, $first->message_id, $first->pop_receipt,
                visibility_timeout => 30, message_text => "updated $index",
            );
            $step = 'delete_message';
            $client->delete_message($name, $updated->message_id, $updated->pop_receipt);
            $client->delete_message($name, $second->message_id, $second->pop_receipt);
            $step = 'clear_messages';
            $client->send_message($name, 'clear-me');
            $client->clear_messages($name);
            die 'SAS clear left visible messages'
                if $client->peek_messages($name, max_messages => 1)->@*;
            $step = 'delete_queue';
            die 'SAS queue delete returned the wrong status'
                unless $client->delete_queue($name)->status == 204;
            $step = 'delete_missing_queue';
            die 'SAS missing-queue delete was not ignored'
                if defined $client->delete_queue("$name-missing", if_exists => 1);
        }

        my $service_index = 0;
        for my $input (
            {
                endpoint => $endpoint,
                credential => Azure::SDK::Core::Credential::Sas->new(token => $service_token),
            },
            { endpoint => "$endpoint?$service_token" },
            { connection_string => "QueueEndpoint=$endpoint;SharedAccessSignature=$service_token" },
        ) {
            my $client = Azure::SDK::Storage::Queues->new($input->%*, options => $options->());
            my $text = 'service ' . ++$service_index;

            $step = 'service_get_queue_properties';
            $client->get_queue_properties($service_queue);
            $step = 'service_send_message';
            $client->send_message($service_queue, $text);
            $step = 'service_peek_messages';
            die 'Service SAS peek returned the wrong message'
                unless grep { $_->message_text eq $text }
                    $client->peek_messages($service_queue, max_messages => 1)->@*;
            $step = 'service_receive_messages';
            my ($message) = $client->receive_messages(
                $service_queue, max_messages => 1, visibility_timeout => 30,
            )->@*;
            die 'Service SAS receive returned the wrong message'
                unless defined $message && $message->message_text eq $text;
            $step = 'service_update_message';
            my $updated = $client->update_message(
                $service_queue, $message->message_id, $message->pop_receipt,
                visibility_timeout => 30, message_text => "$text updated",
            );
            $step = 'service_delete_message';
            $client->delete_message($service_queue, $updated->message_id, $updated->pop_receipt);
            $step = 'service_list_queues';
            eval { $client->list_queues(prefix => $service_queue) };
            my $error = $@;
            die 'Invalid SAS service-list-queues not denied' unless sas_error_status($error) == 403;
            assert_sas_redacted($error, $service_token);
        }

        $step = 'service_invalid_tokens';
        my $read_only = Azure::SDK::Storage::Queues->new(
            endpoint   => $endpoint,
            credential => Azure::SDK::Core::Credential::Sas->new(token => $service_read),
            options    => $options->(),
        );
        $read_only->peek_messages($service_queue, max_messages => 1);
        eval { $read_only->send_message($service_queue, 'not-authorized') };
        my $read_only_error = $@;
        die 'Invalid SAS service-read-only not denied'
            unless sas_error_status($read_only_error) == 403;
        assert_sas_redacted($read_only_error, $service_read);
        for my $case (
            ['service-wrong-resource', $service_wrong],
            ['service-tampered', $service_tampered],
            ['service-expired', $service_expired],
        ) {
            my $client = Azure::SDK::Storage::Queues->new(
                endpoint   => $endpoint,
                credential => Azure::SDK::Core::Credential::Sas->new(token => $case->[1]),
                options    => $options->(),
            );
            eval { $client->peek_messages($service_queue, max_messages => 1) };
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
        print STDERR "SAS-only Queue operation failed (HTTP $status"
            . (defined $case ? ", case $case" : '') . ", step $step)\n";
        exit 1;
    }
    exit 0;
}

plan skip_all => 'Run as the test-03-queue-sas-auth Aspire resource.'
    unless $ENV{ASPIRE_INTEGRATION_TESTS};

my $connection_string = $ENV{QUEUES_CONNECTIONSTRING}
    // $ENV{'ConnectionStrings__queues'};
die "Aspire did not inject a Queue connection string\n"
    unless defined $connection_string && length $connection_string;

my $connection = Azure::SDK::Storage::Queues::ConnectionString->parse($connection_string);
my ($account_key) = $connection_string =~ /(?:\A|;)AccountKey=([^;]+)/i;
die "Aspire did not inject an account key\n" unless defined $account_key;

my $queue = join '-', 'queue-sas', time, $$;
my $service_queue = "$queue-svc";
my $matrix_prefix = join '-', 'queue-sas-matrix', time, $$;
my $owner = Azure::SDK::Storage::Queues->new(connection_string => $connection_string);
my $cleanup_needed = 0;

END {
    if ($cleanup_needed) {
        for my $name ($queue, $service_queue, map { "$matrix_prefix-$_" } 1 .. 3) {
            my $cleaned = eval { $owner->delete_queue($name, if_exists => 1); 1 };
            warn "Queue SAS cleanup failed for $name\n" unless $cleaned;
        }
    }
}

eval {
    $cleanup_needed = 1;
    $owner->create_queue($queue);
    $owner->create_queue($service_queue);
    $owner->send_message($queue, 'sas-only-message');
    1;
} or do {
    my $status = sas_error_status($@);
    die "Queue SAS setup failed (HTTP $status)\n";
};

my ($token) = issue_account_sas($connection->account_name, $account_key, 'q');
my ($expired) = issue_account_sas($connection->account_name, $account_key, 'q', -7200, -3600);
my ($wrong_service) = issue_account_sas($connection->account_name, $account_key, 'b');
my ($not_started) = issue_account_sas($connection->account_name, $account_key, 'q', 3600, 7200);
my ($https_only) = issue_account_sas($connection->account_name, $account_key, 'q', -300, 3600, 'https');
my ($full_token) = issue_account_sas(
    $connection->account_name, $account_key, 'q', -300, 3600, 'https,http', 'rwdlacup', 'sco',
);
my $tampered = $token;
$tampered =~ s/(?<=&)sp=r(?=&)/sp=w/ or die "Unable to tamper SAS fixture\n";
my ($service_token) = issue_service_sas('q', $connection->account_name, $account_key,
    $service_queue, 'raup');
my ($service_read) = issue_service_sas('q', $connection->account_name, $account_key,
    $service_queue, 'r');
my ($service_wrong) = issue_service_sas('q', $connection->account_name, $account_key,
    $queue, 'r');
my ($service_expired) = issue_service_sas('q', $connection->account_name, $account_key,
    $service_queue, 'r', -7200, -3600);
my $service_tampered = $service_read;
$service_tampered =~ s/(?<=&)sp=r(?=&)/sp=a/ or die "Unable to tamper service SAS fixture\n";
my @tokens = ($token, $expired, $tampered, $wrong_service, $not_started, $https_only,
    $full_token, $service_token, $service_read, $service_wrong, $service_tampered,
    $service_expired);
my ($exit_code, $child_stdout, $child_stderr) = run_keyless_child(
    $connection->queue_endpoint, $token, $queue, $expired, $tampered, $wrong_service,
    $not_started, $https_only, $full_token, $matrix_prefix, $service_queue, $service_token,
    $service_read, $service_wrong, $service_tampered, $service_expired,
);
ok($child_stdout eq '', 'SAS process writes no secret or diagnostic output');
is($exit_code, 0, 'Queue account and service SAS operations and denials pass in a SAS-only child process') or do {
    my ($status, $case, $step) = $child_stderr =~ /\ASAS-only Queue operation failed \(HTTP (\d+)(?:, case ([a-z-]+))?, step ([a-z_]+)\)\r?\n\z/;
    diag(defined $status
        ? "SAS child HTTP $status" . (defined $case ? ", case $case" : '') . ", step $step"
        : 'SAS child failed before reporting status');
};
ok(index($child_stderr, $account_key) < 0
    && !grep { index($child_stderr, $_) >= 0 }
        @tokens, map { /(?:\A|&)sig=([^&]+)/ } @tokens,
    'child errors do not disclose the SAS or account key');

my $cleanup_failed = 0;
for my $name ($queue, $service_queue, map { "$matrix_prefix-$_" } 1 .. 3) {
    my $cleaned = eval { $owner->delete_queue($name, if_exists => 1); 1 };
    ok($cleaned, "Queue SAS cleanup completed for $name");
    $cleanup_failed = 1 unless $cleaned;
}
$cleanup_needed = $cleanup_failed;

done_testing();