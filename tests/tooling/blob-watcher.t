use v5.36;
use feature 'class';
no warnings 'experimental::class';

use FindBin qw($Bin);
use lib "$Bin/../../src/lib";

use File::Spec ();
use File::Temp qw(tempdir);
use JSON::PP ();
use MIME::Base64 qw(encode_base64);
use Scalar::Util qw(blessed);
use Test::More;

use Azure::SDK::Core::ClientOptions;
use Azure::SDK::Core::Error;
use Azure::SDK::Core::Response;
use Azure::SDK::Storage::Blobs;
use Azure::SDK::Storage::Blobs::BlobItem;

class WatcherResponse {
    field $body :param = '';
    method body () { return $body; }
}

class RecordingWatcherClient {
    field $lists     :param = [];
    field $downloads :param = {};
    field $create_failure :param = undef;
    field $list_calls = 0;
    field @created;
    field @downloaded;

    method create_container ($container, %options) {
        die $create_failure if defined $create_failure;
        push @created, [ $container, { %options } ];
        return;
    }

    method list_all_blobs ($container) {
        $list_calls++;
        my $result = shift $lists->@*;
        die $result if ref($result) eq 'CODE' && !eval { $result->isa('ARRAY') };
        return $result // [];
    }

    method download_blob ( $container, $name, %options ) {
        push @downloaded, [ $container, $name, { %options } ];
        my $result = $downloads->{$name};
        $result = shift $result->@* if ref($result) eq 'ARRAY';
        die $result
            if Scalar::Util::blessed($result)
            && $result->isa('Azure::SDK::Core::Error');
        die $result if ref($result) eq 'CODE';
        return $result // WatcherResponse->new;
    }

    method created () { return [@created]; }
    method downloaded () { return [@downloaded]; }
    method list_calls () { return $list_calls; }
}

class WatcherPagedTransport {
    field $responses :param = [];
    field @seen;

    method send ($request) {
        push @seen, $request;
        return shift $responses->@*;
    }

    method seen () { return [@seen]; }
}

my $script = File::Spec->rel2abs(
    File::Spec->catfile( $Bin, '..', '..', 'apphosts', 'scripts', 'blob-watcher.pl' )
);
my $loaded = do $script;
die $@ if $@;
die "Unable to load $script: $!" unless defined $loaded;

my $connection_string =
    'BlobEndpoint=http://127.0.0.1:10000/account;AccountName=account;AccountKey=secret';
my $endpoint = 'http://127.0.0.1:10000/account';

sub item ( $name, $etag, %options ) {
    return Azure::SDK::Storage::Blobs::BlobItem->new(
        name           => $name,
        etag           => $etag,
        last_modified  => $options{last_modified} // 'Thu, 01 Jan 2026 00:00:00 GMT',
        content_length => $options{content_length},
    );
}

sub invoke (%options) {
    my $stdout = '';
    my $stderr = '';
    open my $out, '>', \$stdout or die "Unable to capture stdout: $!";
    open my $err, '>', \$stderr or die "Unable to capture stderr: $!";

    my $client = $options{client};
    my %env = (
        BLOBS_CONNECTIONSTRING                 => $connection_string,
        AZURE_SDK_BLOB_CONTAINER               => 'phase3-files',
        AZURE_SDK_BLOB_POLL_INTERVAL_SECONDS   => 0.01,
        AZURE_SDK_BLOB_CHECKPOINT_FILE         => $options{checkpoint_path},
        AZURE_SDK_BLOB_MAX_PRINT_BYTES         => $options{max_bytes} // 1024,
        $options{env} ? $options{env}->%* : (),
    );

    my %run_options = (
        args           => $options{args} // ['--once'],
        env            => \%env,
        stdout         => $out,
        stderr         => $err,
        endpoint       => $endpoint,
        client_factory => sub ($value) {
            is($value, $connection_string, 'passes the connection string to the client factory')
                if $options{check_connection};
            return $client;
        },
        clock => $options{clock} // sub { 1_767_225_600 },
    );
    $run_options{checkpoint_writer} = $options{checkpoint_writer}
        if $options{checkpoint_writer};
    $run_options{flusher} = $options{flusher}
        if $options{flusher};
    $run_options{sleeper} = $options{sleeper}
        if $options{sleeper};

    my $code = run(%run_options);
    close $out;
    close $err;

    return {
        code   => $code,
        stdout => $stdout,
        stderr => $stderr,
        client => $client,
    };
}

sub read_checkpoint ($path) {
    open my $handle, '<:raw', $path or die "Unable to read checkpoint fixture: $!";
    local $/;
    my $checkpoint = JSON::PP->new->utf8->decode(<$handle>);
    close $handle;
    return $checkpoint;
}

subtest 'processes first-seen Blobs in stable order and checkpoints after output' => sub {
    my $root = tempdir(CLEANUP => 1);
    my $path = File::Spec->catfile( $root, 'state', 'processed.json' );
    my $alpha = item(
        'alpha.txt', 'etag-a',
        last_modified  => 'Thu, 01 Jan 2026 00:00:00 GMT',
        content_length => 5,
    );
    my $beta = item(
        'beta.txt', 'etag-b',
        last_modified  => 'Fri, 02 Jan 2026 00:00:00 GMT',
        content_length => 4,
    );
    my $client = RecordingWatcherClient->new(
        lists => [ [ $beta, $alpha ] ],
        downloads => {
            'alpha.txt' => WatcherResponse->new(body => 'alpha'),
            'beta.txt'  => WatcherResponse->new(body => "beta\n"),
        },
    );
    my @events;

    my $result = invoke(
        client          => $client,
        checkpoint_path => $path,
        check_connection => 1,
        env => { AZURE_SDK_BLOB_ENDPOINT_IDENTITY => 'aspire-resource:blobs' },
        flusher => sub ($handle) {
            push @events, 'flush';
            $handle->flush;
        },
        checkpoint_writer => sub ( $checkpoint_path, $checkpoint ) {
            push @events, 'save';
            save_checkpoint( $checkpoint_path, $checkpoint );
        },
    );

    is($result->{code}, 0, '--once succeeds');
    is_deeply(
        $client->created,
        [ [ 'phase3-files', { if_not_exists => 1 } ] ],
        'creates the container idempotently',
    );
    is_deeply(
        [ map { $_->[1] } $client->downloaded->@* ],
        [ 'alpha.txt', 'beta.txt' ],
        'sorts by last-modified time before name',
    );
    is($client->list_calls, 1, 'requests the client-managed complete paged listing');
    is($client->downloaded->[0][2]{if_match}, $alpha, 'downloads with the listed item as If-Match');
    is_deeply(
        \@events,
        [qw(flush save flush flush save flush)],
        'flushes each body before checkpointing and each processed marker afterward',
    );
    like($result->{stdout}, qr/blob-content-begin name=alpha\.txt\nalpha\nblob-content-end/, 'prints bounded body between markers');
    unlike($result->{stdout}, qr/secret|AccountKey/, 'does not print credentials');
    is($result->{stderr}, '', 'prints no errors');

    my $checkpoint = read_checkpoint($path);
    is($checkpoint->{version}, 1, 'writes checkpoint version');
    is($checkpoint->{endpoint}, 'aspire-resource:blobs', 'binds checkpoint to stable endpoint identity');
    is($checkpoint->{container}, 'phase3-files', 'binds checkpoint to container');
    is($checkpoint->{blobs}{'alpha.txt'}{etag}, 'etag-a', 'records the processed ETag');
    ok(!$checkpoint->{blobs}{'alpha.txt'}{etag_is_weak}, 'records ETag strength');
    is($checkpoint->{blobs}{'alpha.txt'}{processed_at}, '2026-01-01T00:00:00Z', 'records processing time');

    my @temporary = glob "$path.*";
    is_deeply(\@temporary, [], 'atomic write leaves no temporary checkpoint');
};

subtest 'follows every listing page through the real Blob client' => sub {
    my $root = tempdir(CLEANUP => 1);
    my $path = File::Spec->catfile( $root, 'processed.json' );
    my $first_page = <<'XML';
<EnumerationResults ContainerName="phase3-files"><Blobs>
  <Blob><Name>alpha.txt</Name><Properties><Etag>etag-a</Etag><Last-Modified>Thu, 01 Jan 2026 00:00:00 GMT</Last-Modified><Content-Length>5</Content-Length></Properties></Blob>
</Blobs><NextMarker>page two</NextMarker></EnumerationResults>
XML
    my $second_page = <<'XML';
<EnumerationResults ContainerName="phase3-files"><Blobs>
  <Blob><Name>beta.txt</Name><Properties><Etag>etag-b</Etag><Last-Modified>Fri, 02 Jan 2026 00:00:00 GMT</Last-Modified><Content-Length>4</Content-Length></Properties></Blob>
</Blobs><NextMarker/></EnumerationResults>
XML
    my $transport = WatcherPagedTransport->new(
        responses => [
            Azure::SDK::Core::Response->new(status => 201),
            Azure::SDK::Core::Response->new(status => 200, body => $first_page),
            Azure::SDK::Core::Response->new(status => 200, body => $second_page),
            Azure::SDK::Core::Response->new(status => 200, body => 'alpha'),
            Azure::SDK::Core::Response->new(status => 200, body => 'beta'),
        ],
    );
    my $key = encode_base64('watcher-test-key', '');
    my $client = Azure::SDK::Storage::Blobs->new(
        connection_string => "BlobEndpoint=$endpoint;AccountName=account;AccountKey=$key",
        options => Azure::SDK::Core::ClientOptions->new(
            diagnostics_enabled => 0,
            max_retries         => 0,
            transport           => $transport,
        ),
    );

    my $result = invoke(checkpoint_path => $path, client => $client);

    is($result->{code}, 0, 'paged watcher poll succeeds');
    is(scalar $transport->seen->@*, 5, 'container create, two pages, and two downloads are sent');
    like($transport->seen->[2]->url, qr/[?&]marker=page%20two(?:&|\z)/, 'continuation marker reaches the next page');
    is($transport->seen->[3]->header('if-match'), '"etag-a"', 'first page item uses conditional download');
    is($transport->seen->[4]->header('if-match'), '"etag-b"', 'second page item uses conditional download');
    like($result->{stdout}, qr/blob-processed container=phase3-files name=alpha\.txt/, 'first page item is processed');
    like($result->{stdout}, qr/blob-processed container=phase3-files name=beta\.txt/, 'second page item is processed');
};

subtest 'skips unchanged ETags and reprocesses overwrites' => sub {
    my $root = tempdir(CLEANUP => 1);
    my $path = File::Spec->catfile( $root, 'processed.json' );
    my $original = item('alpha.txt', 'etag-a', content_length => 5);
    my $first = invoke(
        checkpoint_path => $path,
        client => RecordingWatcherClient->new(
            lists => [ [$original] ],
            downloads => { 'alpha.txt' => WatcherResponse->new(body => 'alpha') },
        ),
    );
    is($first->{code}, 0, 'first processing succeeds');

    my $unchanged_client = RecordingWatcherClient->new(lists => [ [$original] ]);
    my $unchanged = invoke(checkpoint_path => $path, client => $unchanged_client);
    is($unchanged->{code}, 0, 'unchanged poll succeeds');
    is_deeply($unchanged_client->downloaded, [], 'unchanged ETag is not downloaded');
    unlike($unchanged->{stdout}, qr/blob-detected/, 'unchanged ETag produces no item output');

    my $changed = item('alpha.txt', 'etag-b', content_length => 4);
    my $changed_client = RecordingWatcherClient->new(
        lists => [ [$changed] ],
        downloads => { 'alpha.txt' => WatcherResponse->new(body => 'beta') },
    );
    my $changed_result = invoke(checkpoint_path => $path, client => $changed_client);
    is($changed_result->{code}, 0, 'changed poll succeeds');
    is(scalar $changed_client->downloaded->@*, 1, 'changed ETag is downloaded');
    is(read_checkpoint($path)->{blobs}{'alpha.txt'}{etag}, 'etag-b', 'new ETag replaces old state');
};

subtest 'records oversized ETags as stable rejections' => sub {
    my $root = tempdir(CLEANUP => 1);
    my $path = File::Spec->catfile( $root, 'processed.json' );
    my $large = item('large.bin', 'etag-large', content_length => 5);
    my $client = RecordingWatcherClient->new(lists => [ [$large] ]);

    my $first = invoke(
        checkpoint_path => $path,
        max_bytes       => 4,
        client          => $client,
    );
    is($first->{code}, 0, 'oversized item is a handled rejection');
    is_deeply($client->downloaded, [], 'known oversized item is not downloaded');
    like($first->{stdout}, qr/reason=content-length-exceeds-limit/, 'logs a safe rejection reason');
    is(
        read_checkpoint($path)->{blobs}{'large.bin'}{rejected_reason},
        'content-length-exceeds-limit',
        'persists the rejection reason',
    );

    my $again_client = RecordingWatcherClient->new(lists => [ [$large] ]);
    my $again = invoke(
        checkpoint_path => $path,
        max_bytes       => 4,
        client          => $again_client,
    );
    is($again->{code}, 0, 'unchanged rejected item is skipped');
    is($again->{stdout}, '', 'stable rejection does not flood output');
};

subtest 'failed downloads and 412 responses remain retryable' => sub {
    my $root = tempdir(CLEANUP => 1);
    my $path = File::Spec->catfile( $root, 'processed.json' );
    my $blob = item('alpha.txt', 'etag-a', content_length => 5);
    my $failure = Azure::SDK::Core::Error->new(message => 'temporary', status => 500);
    my $failed_client = RecordingWatcherClient->new(
        lists => [ [$blob] ],
        downloads => { 'alpha.txt' => $failure },
    );

    my $failed = invoke(checkpoint_path => $path, client => $failed_client);
    is($failed->{code}, 1, 'failed download fails a once poll');
    like($failed->{stdout}, qr/reason=download-failed/, 'download failure is logged safely');
    ok(!-e $path, 'failed download is not checkpointed');

    my $retry_client = RecordingWatcherClient->new(
        lists => [ [$blob] ],
        downloads => { 'alpha.txt' => WatcherResponse->new(body => 'alpha') },
    );
    is(invoke(checkpoint_path => $path, client => $retry_client)->{code}, 0, 'next poll retries successfully');
    is(read_checkpoint($path)->{blobs}{'alpha.txt'}{etag}, 'etag-a', 'retry records the ETag');

    unlink $path;
    my $changed = Azure::SDK::Core::Error->new(message => 'changed', status => 412);
    my $changed_client = RecordingWatcherClient->new(
        lists => [ [$blob] ],
        downloads => { 'alpha.txt' => $changed },
    );
    my $changed_result = invoke(checkpoint_path => $path, client => $changed_client);
    is($changed_result->{code}, 1, '412 fails a once poll');
    like($changed_result->{stdout}, qr/reason=etag-changed/, '412 requests a fresh listing');
    ok(!-e $path, 'stale listed ETag is not checkpointed');
};

subtest 'rejects corrupt and mismatched checkpoints before remote work' => sub {
    my $root = tempdir(CLEANUP => 1);
    my $path = File::Spec->catfile( $root, 'processed.json' );
    open my $handle, '>:raw', $path or die "Unable to create corrupt checkpoint: $!";
    print {$handle} '{not-json';
    close $handle;

    my $corrupt_client = RecordingWatcherClient->new;
    my $corrupt = invoke(checkpoint_path => $path, client => $corrupt_client);
    is($corrupt->{code}, 1, 'corrupt checkpoint fails startup');
    like($corrupt->{stderr}, qr/not valid JSON/, 'corruption is explained');
    is_deeply($corrupt_client->created, [], 'corruption prevents remote work');

    save_checkpoint($path, new_checkpoint('http://other.example', 'phase3-files'));
    my $mismatch = invoke(
        checkpoint_path => $path,
        client          => RecordingWatcherClient->new,
    );
    is($mismatch->{code}, 1, 'endpoint mismatch fails startup');
    like($mismatch->{stderr}, qr/endpoint does not match/, 'identity mismatch is explained');

    my $invalid = new_checkpoint($endpoint, 'phase3-files');
    $invalid->{blobs}{'alpha.txt'} = {
        etag         => 'etag-a',
        etag_is_weak => undef,
        processed_at => '2026-01-01T00:00:00Z',
    };
    open $handle, '>:raw', $path or die "Unable to create invalid checkpoint: $!";
    print {$handle} JSON::PP->new->canonical->encode($invalid);
    close $handle;

    my $invalid_client = RecordingWatcherClient->new;
    my $invalid_result = invoke(checkpoint_path => $path, client => $invalid_client);
    is($invalid_result->{code}, 1, 'ambiguous ETag strength fails startup');
    like($invalid_result->{stderr}, qr/Blob entry is invalid/, 'invalid entry is explained');
    is_deeply($invalid_client->created, [], 'invalid entry prevents remote work');
};

subtest 'startup and checkpoint failures preserve retryable state' => sub {
    my $root = tempdir(CLEANUP => 1);
    my $path = File::Spec->catfile( $root, 'processed.json' );
    my $create_failure = RecordingWatcherClient->new(
        create_failure => "container failed with $connection_string\n",
    );
    my $startup = invoke(checkpoint_path => $path, client => $create_failure);
    is($startup->{code}, 1, 'container failure exits unsuccessfully');
    is($startup->{stderr}, "Unable to create Blob container.\n", 'startup error is redacted');

    my $blob = item('alpha.txt', 'etag-a', content_length => 5);
    my $client = RecordingWatcherClient->new(
        lists => [ [$blob] ],
        downloads => { 'alpha.txt' => WatcherResponse->new(body => 'alpha') },
    );
    my @events;
    my $failed_save = invoke(
        checkpoint_path => $path,
        client          => $client,
        flusher         => sub ($handle) {
            push @events, 'flush';
            $handle->flush;
        },
        checkpoint_writer => sub ( $checkpoint_path, $checkpoint ) {
            push @events, 'save';
            die "disk full\n";
        },
    );
    is($failed_save->{code}, 1, 'checkpoint failure fails a once poll');
    is_deeply(\@events, [qw(flush save)], 'output is flushed before attempted persistence');
    like($failed_save->{stdout}, qr/blob-content-end/, 'body output completed before persistence');
    ok(!-e $path, 'failed persistence leaves the ETag retryable');

    my $attempts = 0;
    my $retry_client = RecordingWatcherClient->new(
        lists => [ [$blob], [$blob] ],
        downloads => {
            'alpha.txt' => [
                WatcherResponse->new(body => 'alpha'),
                WatcherResponse->new(body => 'alpha'),
            ],
        },
    );
    my $retry = invoke(
        args            => [],
        checkpoint_path => $path,
        client          => $retry_client,
        checkpoint_writer => sub ( $checkpoint_path, $checkpoint ) {
            $attempts++;
            die "disk full\n" if $attempts == 1;
            save_checkpoint( $checkpoint_path, $checkpoint );
        },
        sleeper => sub ($seconds) {
            $SIG{TERM}->() if $attempts == 2;
        },
    );
    is($retry->{code}, 0, 'long-running watcher recovers after persistence failure');
    is(scalar $retry_client->downloaded->@*, 2, 'failed persistence retries the same ETag');
    is(read_checkpoint($path)->{blobs}{'alpha.txt'}{etag}, 'etag-a', 'retry persists the ETag');
};

subtest 'retries poll failures with backoff and stops cleanly on TERM' => sub {
    my $root = tempdir(CLEANUP => 1);
    my $path = File::Spec->catfile( $root, 'processed.json' );
    my $client = RecordingWatcherClient->new(
        lists => [ sub { die "list failed\n" }, [] ],
    );
    my @sleeps;

    my $result = invoke(
        args            => [],
        checkpoint_path => $path,
        client          => $client,
        sleeper => sub ($seconds) {
            push @sleeps, $seconds;
            ok(ref $SIG{INT} eq 'CODE', 'INT handler is installed');
            ok(ref $SIG{TERM} eq 'CODE', 'TERM handler is installed');
            $SIG{TERM}->() if @sleeps == 2;
        },
    );

    is($result->{code}, 0, 'signal produces a clean watcher exit');
    is($client->list_calls, 2, 'list is retried after failure');
    is_deeply(\@sleeps, [ 0.01, 0.01 ], 'backs off between polls');
    like($result->{stderr}, qr/Blob watcher poll failed/, 'poll failure is reported');
};

done_testing();