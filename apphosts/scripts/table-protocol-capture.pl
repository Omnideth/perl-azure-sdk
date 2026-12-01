#!/usr/bin/env perl

use v5.36;
use feature 'class';
no warnings 'experimental::class';

use FindBin qw($Bin);
use lib "$Bin/../../src/lib";

use File::Path qw(make_path);
use File::Spec ();

use Azure::SDK::Core::ClientOptions;
use Azure::SDK::Core::Transport;
use Azure::SDK::Core::Transport::Default;
use Azure::SDK::Storage::Tables;
use Azure::SDK::Storage::Tables::Entity;
use Azure::SDK::Storage::Tables::Transaction;

class TableCaptureTransport :isa(Azure::SDK::Core::Transport) {
    use Carp qw(croak);

    field $output_dir :param;
    field $inner      :param = undef;
    field $next_fixture = undef;

    ADJUST {
        croak 'Table capture output directory is required'
            unless defined $output_dir && length $output_dir;
        $inner //= Azure::SDK::Core::Transport::Default->new;
    }

    method capture_next ($name) {
        croak 'Table fixture name must be a simple MIME filename'
            unless defined $name && $name =~ /\A[A-Za-z0-9][A-Za-z0-9.-]*\.mime\z/;
        croak 'A Table fixture capture is already pending'
            if defined $next_fixture;
        $next_fixture = $name;
        return $self;
    }

    method send ($request) {
        my $response = $inner->send($request);
        return $response unless defined $next_fixture;

        my $name = $next_fixture;
        $next_fixture = undef;
        my $body = $response->body // '';
        croak "Table fixture '$name' response body is empty"
            unless length $body;
        $body = _sanitize_multipart($body);

        my $path = File::Spec->catfile($output_dir, $name);
        open my $handle, '>:raw', $path
            or croak "Unable to write Table fixture '$path': $!";
        print {$handle} $body;
        close $handle
            or croak "Unable to close Table fixture '$path': $!";
        say "captured=$name status=" . $response->status;
        return $response;
    }

    sub _sanitize_multipart ($body) {
        my $boundary_id = qr/(?:[0-9a-f]{32}|[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})/i;
        $body =~ s/batchresponse_$boundary_id/batchresponse_fixture/g;
        $body =~ s/changesetresponse_$boundary_id/changesetresponse_fixture/g;
        $body =~ s{https?://[^/\r\n]+/devstoreaccount1/}{https://fixture.table.core.windows.net/}g;
        $body =~ s/^ETag:[^\r\n]*/ETag: W\/"fixture-etag"/gmi;
        $body =~ s/RequestId:[^\\\r\n]*/RequestId:[REDACTED]/gi;
        $body =~ s/Time:[^"\\\r\n]*/Time:[REDACTED]/gi;
        return $body;
    }
}

my $connection_string = $ENV{TABLES_CONNECTIONSTRING}
    // $ENV{'ConnectionStrings__tables'};
die "Aspire did not inject a Table connection string\n"
    unless defined $connection_string && length $connection_string;

my $fixture_dir = File::Spec->rel2abs(
    $ENV{AZURE_SDK_TABLE_FIXTURE_DIR} // '../../tests/fixtures/table',
    $Bin,
);
make_path($fixture_dir);

my $transport = TableCaptureTransport->new(output_dir => $fixture_dir);
my $client = Azure::SDK::Storage::Tables->new(
    connection_string => $connection_string,
    options => Azure::SDK::Core::ClientOptions->new(
        diagnostics_enabled => 0,
        max_retries         => 0,
        transport           => $transport,
    ),
);

my $table = 'Phase4FixtureBatch';
my $partition = 'fixture-partition';
my $cleanup_needed = 0;
END {
    eval { $client->delete_table($table, if_exists => 1) }
        if $cleanup_needed;
}

$client->delete_table($table, if_exists => 1);
$client->create_table($table);
$cleanup_needed = 1;

my $success = Azure::SDK::Storage::Tables::Transaction->new
    ->insert(Azure::SDK::Storage::Tables::Entity->new(
        partition_key => $partition,
        row_key       => '001',
        properties    => { Name => 'Captured first' },
    ))
    ->insert(Azure::SDK::Storage::Tables::Entity->new(
        partition_key => $partition,
        row_key       => '002',
        properties    => { Name => 'Captured second' },
    ));
$transport->capture_next('transaction-success.mime');
$client->submit_transaction($table, $success);

my $failure = Azure::SDK::Storage::Tables::Transaction->new
    ->insert(Azure::SDK::Storage::Tables::Entity->new(
        partition_key => $partition,
        row_key       => '003',
        properties    => { Name => 'Must roll back' },
    ))
    ->insert(Azure::SDK::Storage::Tables::Entity->new(
        partition_key => $partition,
        row_key       => '001',
        properties    => { Name => 'Conflict' },
    ));
$transport->capture_next('transaction-error.mime');
eval { $client->submit_transaction($table, $failure) };
die "Expected EntityAlreadyExists at operation index 1\n"
    unless ref $@
    && $@->isa('Azure::SDK::Storage::Tables::TransactionError')
    && ($@->code // '') eq 'EntityAlreadyExists'
    && $@->operation_index == 1;

$client->delete_table($table);
$cleanup_needed = 0;
say 'Table protocol fixture capture complete';