use v5.36;
use feature 'class';
no warnings 'experimental::class';

use FindBin qw($Bin);
use lib "$Bin/../../src/lib";

use File::Spec ();
use Test::More;

class DownloadResponse {
    field $status :param = 200;
    field $body   :param = 'fixture body';

    method status () { return $status; }
    method body () { return $body; }
}

class RecordingDownloadClient {
    field $response :param = DownloadResponse->new;
    field $failure  :param = undef;
    field @downloads;

    method download_blob ($container, $blob, %options) {
        die $failure if defined $failure;
        push @downloads, [ $container, $blob, { %options } ];
        return $response;
    }

    method downloads () { return [@downloads]; }
}

my $script = File::Spec->rel2abs(
    File::Spec->catfile( $Bin, '..', 'manual', 'blob-test.pl' )
);
my $loaded = do $script;
die $@ if $@;
die "Unable to load $script: $!" unless defined $loaded;

my $connection_string =
    'BlobEndpoint=http://127.0.0.1:10000/account;AccountName=account;AccountKey=secret';

sub invoke (%options) {
    my $stdout = '';
    my $stderr = '';
    open my $out, '>', \$stdout or die "Unable to capture stdout: $!";
    open my $err, '>', \$stderr or die "Unable to capture stderr: $!";

    my $client = $options{client} // RecordingDownloadClient->new;
    my $seen_connection;
    my $factory_calls = 0;
    my $code = run(
        args   => [ ($options{args} // [])->@* ],
        env    => $options{env} // { BLOBS_CONNECTIONSTRING => $connection_string },
        stdout => $out,
        stderr => $err,
        client_factory => sub ($value) {
            $factory_calls++;
            $seen_connection = $value;
            return $client;
        },
    );

    return {
        code            => $code,
        stdout          => $stdout,
        stderr          => $stderr,
        client          => $client,
        factory_calls   => $factory_calls,
        seen_connection => $seen_connection,
    };
}

subtest 'downloads and prints bounded bytes with safe defaults' => sub {
    my $body = "alpha\x00bytes\xff";
    my $result = invoke(
        client => RecordingDownloadClient->new(
            response => DownloadResponse->new(body => $body),
        ),
    );

    is($result->{code}, 0, 'returns success after a confirmed download');
    is($result->{seen_connection}, $connection_string, 'uses the resource connection string');
    is_deeply(
        $result->{client}->downloads,
        [ [ 'manual-validation', 'alpha-blob.txt', {} ] ],
        'downloads the default Blob',
    );
    is(
        $result->{stdout},
        "blob-content-begin container=manual-validation name=alpha-blob.txt\n"
            . $body
            . "\nblob-content-end container=manual-validation name=alpha-blob.txt\n",
        'preserves raw body bytes between markers',
    );
    unlike($result->{stdout}, qr/secret/, 'does not print credentials');
    is($result->{stderr}, '', 'prints no error');
};

subtest 'supports fallback configuration and explicit names' => sub {
    my $result = invoke(
        args => [ '--container', 'custom-container', '--blob', 'nested/item.txt' ],
        env  => { 'ConnectionStrings__blobs' => $connection_string },
    );

    is($result->{code}, 0, 'fallback configuration succeeds');
    is($result->{seen_connection}, $connection_string, 'uses the Aspire fallback name');
    is_deeply(
        $result->{client}->downloads,
        [ [ 'custom-container', 'nested/item.txt', {} ] ],
        'uses explicit names',
    );
};

subtest 'rejects invalid input before client creation' => sub {
    my @cases = (
        [ 'unknown option', [ '--unknown' ], {}, qr/Unknown option: unknown.*Usage:/s ],
        [ 'empty container', [ '--container', '', '--blob', 'item' ], {}, qr/must not be empty/ ],
        [ 'empty blob', [ '--container', 'items', '--blob', '' ], {}, qr/must not be empty/ ],
        [ 'missing connection', [], {}, qr/No Blob connection string/ ],
        [
            'invalid print limit',
            [],
            { BLOBS_CONNECTIONSTRING => $connection_string, AZURE_SDK_BLOB_MAX_PRINT_BYTES => 'many' },
            qr/must be a positive integer/,
        ],
    );

    for my $case (@cases) {
        my ( $label, $args, $env, $message ) = @{$case};
        my $result = invoke( args => $args, env => $env );
        is($result->{code}, 2, "$label is a usage error");
        like($result->{stderr}, $message, "$label is explained");
        is($result->{factory_calls}, 0, "$label does not create a client");
    }
};

subtest 'bounds output and redacts unexpected failures' => sub {
    my $oversized = invoke(
        env => {
            BLOBS_CONNECTIONSTRING         => $connection_string,
            AZURE_SDK_BLOB_MAX_PRINT_BYTES => 4,
        },
        client => RecordingDownloadClient->new(
            response => DownloadResponse->new(body => '12345'),
        ),
    );
    is($oversized->{code}, 1, 'oversized body is an operational failure');
    is($oversized->{stdout}, '', 'oversized body is not printed');
    like($oversized->{stderr}, qr/exceeds the configured print limit/, 'limit is explained');

    my $failure = invoke(
        client => RecordingDownloadClient->new(failure => "failed with $connection_string\n"),
    );
    is($failure->{code}, 1, 'unexpected exception is an operational failure');
    is($failure->{stdout}, '', 'failed download prints no body');
    is($failure->{stderr}, "Blob download failed\n", 'unexpected exception details are redacted');

    my $unconfirmed = invoke(
        client => RecordingDownloadClient->new(
            response => DownloadResponse->new(status => 500),
        ),
    );
    is($unconfirmed->{code}, 1, 'unconfirmed response is an operational failure');
    like($unconfirmed->{stderr}, qr/not confirmed/, 'unconfirmed response is explained');
};

subtest 'prints help without creating a client' => sub {
    my $result = invoke(args => ['--help']);

    is($result->{code}, 0, 'help succeeds');
    like($result->{stdout}, qr/^Usage:/, 'help is printed');
    is($result->{factory_calls}, 0, 'help does not create a client');
};

done_testing();