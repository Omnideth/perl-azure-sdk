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
use Azure::SDK::Storage::Blobs;
use Azure::SDK::Storage::Blobs::ConnectionString;

if ($ENV{AZURE_SDK_SAS_CHILD}) {
    my $step = 'setup';
    my $success = eval {
        assert_keyless_environment();

        my @input = map { scalar <STDIN> } 1 .. 16;
        die 'Missing SAS input' if grep { !defined $_ } @input;
        chomp @input;
        my ($endpoint, $token, $container, $blob, $expired, $tampered, $wrong_service,
            $not_started, $https_only, $full_token, $prefix, $service_token, $service_read,
            $service_wrong, $service_tampered, $service_expired) = @input;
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
            { connection_string => "BlobEndpoint=$endpoint;SharedAccessSignature=$token" },
        ) {
            my $client = Azure::SDK::Storage::Blobs->new($input->%*, options => $options->());
            die 'SAS download returned the wrong body'
                unless $client->download_blob($container, $blob)->body eq 'sas-only-blob';

            eval { $client->upload_blob(
                $container, 'not-authorized.txt', 'not-authorized',
                content_type => 'text/plain', overwrite => 1,
            ) };
            my $error = $@;
            die 'Read-only SAS uploaded a blob' unless sas_error_status($error) == 403;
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
            my $client = Azure::SDK::Storage::Blobs->new(
                endpoint   => $endpoint,
                credential => Azure::SDK::Core::Credential::Sas->new(token => $case->[1]),
                options    => $options->(),
            );
            eval { $client->download_blob($container, $blob) };
            my $error = $@;
            die "Invalid SAS $case->[0] not denied" unless sas_error_status($error) == 403;
            assert_sas_redacted($error, $case->[1]);
        }

        if (($ENV{AZURE_SDK_TEST_MODE} // 'emulator') eq 'live') {
            $step = 'https_only';
            my $client = Azure::SDK::Storage::Blobs->new(
                endpoint   => $endpoint,
                credential => Azure::SDK::Core::Credential::Sas->new(token => $https_only),
                options    => $options->(),
            );
            die 'HTTPS-only SAS download returned the wrong body'
                unless $client->download_blob($container, $blob)->body eq 'sas-only-blob';
        }

        my $index = 0;
        for my $input (
            {
                endpoint => $endpoint,
                credential => Azure::SDK::Core::Credential::Sas->new(token => $full_token),
            },
            { endpoint => "$endpoint?$full_token" },
            { connection_string => "BlobEndpoint=$endpoint;SharedAccessSignature=$full_token" },
        ) {
            my $client = Azure::SDK::Storage::Blobs->new($input->%*, options => $options->());
            my $name = join '-', $prefix, ++$index;
            my @blobs = ('sas/one.txt', "sas/nested name/\x{e5}.txt");
            my $body = "sas matrix body $index";

            $step = 'create_container';
            $client->create_container($name);
            die 'SAS container create was not idempotent'
                if defined $client->create_container($name, if_not_exists => 1);
            $step = 'upload_blob';
            $client->upload_blob($name, $_, $body, content_type => 'text/plain', overwrite => 1)
                for @blobs;
            $step = 'list_all_blobs';
            my $items = $client->list_all_blobs($name, prefix => 'sas/', max_results => 1);
            die 'SAS listing returned the wrong blobs'
                unless join("\n", sort map { $_->name } @$items) eq join("\n", sort @blobs);
            $step = 'list_blobs_pager';
            die 'SAS pager returned no blob'
                unless defined $client->list_blobs_pager($name, max_results => 1)->next_item;
            my ($item) = grep { $_->name eq $blobs[1] } @$items;
            $step = 'get_blob_properties';
            $client->get_blob_properties($name, $blobs[1], if_match => $item);
            $step = 'download_blob';
            die 'SAS conditional download returned the wrong body'
                unless $client->download_blob($name, $blobs[1], if_match => $item)->body eq $body;
            $step = 'delete_blob';
            $client->delete_blob($name, $blobs[1], if_match => $item);
            $client->delete_blob($name, $blobs[0]);
            die 'SAS missing-blob delete was not idempotent'
                if defined $client->delete_blob($name, $blobs[0], if_exists => 1);
            $step = 'delete_container';
            $client->delete_container($name);
        }

        my $service_index = 0;
        for my $input (
            {
                endpoint => $endpoint,
                credential => Azure::SDK::Core::Credential::Sas->new(token => $service_token),
            },
            { endpoint => "$endpoint?$service_token" },
            { connection_string => "BlobEndpoint=$endpoint;SharedAccessSignature=$service_token" },
        ) {
            my $client = Azure::SDK::Storage::Blobs->new($input->%*, options => $options->());
            my $name = 'svc/blob-' . ++$service_index . '.txt';

            $step = 'service_upload_blob';
            $client->upload_blob($container, $name, 'service sas',
                content_type => 'text/plain', overwrite => 1);
            $step = 'service_download_blob';
            die 'Service SAS download returned the wrong body'
                unless $client->download_blob($container, $name)->body eq 'service sas';
            $step = 'service_get_blob_properties';
            $client->get_blob_properties($container, $name);
            $step = 'service_list_all_blobs';
            die 'Service SAS listing omitted the blob'
                unless grep { $_->name eq $name }
                    $client->list_all_blobs($container, prefix => 'svc/')->@*;
            $step = 'service_delete_blob';
            $client->delete_blob($container, $name);
            $step = 'service_create_container';
            eval { $client->create_container("$prefix-svc") };
            my $error = $@;
            die 'Invalid SAS service-container-create not denied'
                unless sas_error_status($error) == 403;
            assert_sas_redacted($error, $service_token);
        }

        $step = 'service_invalid_tokens';
        my $read_only = Azure::SDK::Storage::Blobs->new(
            endpoint   => $endpoint,
            credential => Azure::SDK::Core::Credential::Sas->new(token => $service_read),
            options    => $options->(),
        );
        die 'Read-only service SAS download returned the wrong body'
            unless $read_only->download_blob($container, $blob)->body eq 'sas-only-blob';
        eval { $read_only->upload_blob($container, 'svc/not-authorized.txt', 'no',
            content_type => 'text/plain', overwrite => 1) };
        my $read_only_error = $@;
        die 'Invalid SAS service-read-only not denied'
            unless sas_error_status($read_only_error) == 403;
        assert_sas_redacted($read_only_error, $service_read);
        for my $case (
            ['service-wrong-resource', $service_wrong],
            ['service-tampered', $service_tampered],
            ['service-expired', $service_expired],
        ) {
            my $client = Azure::SDK::Storage::Blobs->new(
                endpoint   => $endpoint,
                credential => Azure::SDK::Core::Credential::Sas->new(token => $case->[1]),
                options    => $options->(),
            );
            eval { $client->download_blob($container, $blob) };
            my $error = $@;
            die "Invalid SAS $case->[0] not denied" unless sas_error_status($error) == 403;
            assert_sas_redacted($error, $case->[1]);
        }

        $step = 'diagnostics';
        die 'SAS diagnostics were not captured' unless @logs;
        assert_sas_redacted(join("\n", @logs), @input[1, 4 .. 9, 11 .. 15]);
        1;
    };
    if (!$success) {
        my $status = sas_error_status($@);
        my $case = $@ =~ /\A(?:Invalid SAS ([a-z-]+) not denied|SAS (disclosure))/
            ? $1 // $2 : undef;
        print STDERR "SAS-only Blob operation failed (HTTP $status"
            . (defined $case ? ", case $case" : '') . ", step $step)\n";
        exit 1;
    }
    exit 0;
}

plan skip_all => 'Run as the test-03-blob-sas-auth Aspire resource.'
    unless $ENV{ASPIRE_INTEGRATION_TESTS};

my $connection_string = $ENV{BLOBS_CONNECTIONSTRING}
    // $ENV{'ConnectionStrings__blobs'};
die "Aspire did not inject a Blob connection string\n"
    unless defined $connection_string && length $connection_string;

my $connection = Azure::SDK::Storage::Blobs::ConnectionString->parse($connection_string);
my ($account_key) = $connection_string =~ /(?:\A|;)AccountKey=([^;]+)/i;
die "Aspire did not inject an account key\n" unless defined $account_key;

my $container = join '-', 'blob-sas', time, $$;
my $matrix_prefix = join '-', 'blob-sas-matrix', time, $$;
my $blob = 'download.txt';
my $owner = Azure::SDK::Storage::Blobs->new(connection_string => $connection_string);
my $cleanup_needed = 0;

END {
    if ($cleanup_needed) {
        for my $name ($container, map { "$matrix_prefix-$_" } 1 .. 3, 'svc') {
            my $cleaned = eval { $owner->delete_container($name, if_exists => 1); 1 };
            warn "Blob SAS cleanup failed for $name\n" unless $cleaned;
        }
    }
}

eval { $owner->create_container($container) } or do {
    my $status = sas_error_status($@);
    die "Blob SAS setup create failed (HTTP $status)\n";
};
$cleanup_needed = 1;
eval { $owner->upload_blob(
    $container,
    $blob,
    'sas-only-blob',
    content_type => 'text/plain',
    overwrite => 1,
) } or do {
    my $status = sas_error_status($@);
    die "Blob SAS setup upload failed (HTTP $status)\n";
};

my ($token) = issue_account_sas($connection->account_name, $account_key, 'b');
my ($expired) = issue_account_sas($connection->account_name, $account_key, 'b', -7200, -3600);
my ($wrong_service) = issue_account_sas($connection->account_name, $account_key, 'q');
my ($not_started) = issue_account_sas($connection->account_name, $account_key, 'b', 3600, 7200);
my ($https_only) = issue_account_sas($connection->account_name, $account_key, 'b', -300, 3600, 'https');
my ($full_token) = issue_account_sas(
    $connection->account_name, $account_key, 'b', -300, 3600, 'https,http', 'rwdlacup', 'sco',
);
my $tampered = $token;
$tampered =~ s/(?<=&)sp=r(?=&)/sp=w/ or die "Unable to tamper SAS fixture\n";
my ($service_token) = issue_service_sas('b', $connection->account_name, $account_key,
    $container, 'racwdl');
my ($service_read) = issue_service_sas('b', $connection->account_name, $account_key,
    $container, 'r');
my ($service_wrong) = issue_service_sas('b', $connection->account_name, $account_key,
    "$container-other", 'r');
my ($service_expired) = issue_service_sas('b', $connection->account_name, $account_key,
    $container, 'r', -7200, -3600);
my $service_tampered = $service_read;
$service_tampered =~ s/(?<=&)sp=r(?=&)/sp=w/ or die "Unable to tamper service SAS fixture\n";
my @tokens = ($token, $expired, $tampered, $wrong_service, $not_started, $https_only,
    $full_token, $service_token, $service_read, $service_wrong, $service_tampered,
    $service_expired);
my ($exit_code, $child_stdout, $child_stderr) = run_keyless_child(
    $connection->blob_endpoint, $token, $container, $blob, $expired, $tampered, $wrong_service,
    $not_started, $https_only, $full_token, $matrix_prefix, $service_token, $service_read,
    $service_wrong, $service_tampered, $service_expired,
);
ok($child_stdout eq '', 'SAS process writes no secret or diagnostic output');

is($exit_code, 0, 'Blob account and service SAS operations and denials pass in a SAS-only child process') or do {
    my ($status, $case, $step) = $child_stderr =~ /\ASAS-only Blob operation failed \(HTTP (\d+)(?:, case ([a-z-]+))?, step ([a-z_]+)\)\r?\n\z/;
    diag(defined $status
        ? "SAS child HTTP $status" . (defined $case ? ", case $case" : '') . ", step $step"
        : 'SAS child failed before reporting status');
};
ok(index($child_stderr, $account_key) < 0
    && !grep { index($child_stderr, $_) >= 0 }
        @tokens, map { /(?:\A|&)sig=([^&]+)/ } @tokens,
    'child errors do not disclose the SAS or account key');

my $cleanup_failed = 0;
for my $name ($container, map { "$matrix_prefix-$_" } 1 .. 3, 'svc') {
    my $cleaned = eval { $owner->delete_container($name, if_exists => 1); 1 };
    ok($cleaned, "Blob SAS cleanup completed for $name");
    $cleanup_failed = 1 unless $cleaned;
}
$cleanup_needed = $cleanup_failed;

done_testing();