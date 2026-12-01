use v5.36;
use feature 'class';
no warnings 'experimental::class';

use FindBin qw($Bin);
use lib "$Bin/../../src/lib";

use File::Path qw(make_path);
use File::Spec ();
use File::Temp qw(tempdir);
use Test::More;

class UploadResponse {
    field $status :param = 201;
    field $etag   :param = '"0xABC"';

    method status () { return $status; }
    method header ($name) { return lc($name) eq 'etag' ? $etag : undef; }
}

class RecordingUploadClient {
    field $response :param = UploadResponse->new;
    field $failure  :param = undef;
    field @created;
    field @uploaded;

    method create_container ($container, %options) {
        push @created, [ $container, { %options } ];
        return;
    }

    method upload_blob ( $container, $blob, $body, %options ) {
        die $failure if defined $failure;
        push @uploaded, [ $container, $blob, $body, { %options } ];
        return $response;
    }

    method created () { return [@created]; }
    method uploaded () { return [@uploaded]; }
}

my $script = File::Spec->rel2abs(
    File::Spec->catfile( $Bin, '..', '..', 'apphosts', 'scripts', 'blob-uploader.pl' )
);
my $loaded = do $script;
die $@ if $@;
die "Unable to load $script: $!" unless defined $loaded;

my $connection_string =
    'BlobEndpoint=http://127.0.0.1:10000/account;AccountName=account;AccountKey=secret';

sub write_bytes ( $path, $bytes ) {
    my ( undef, $directory ) = File::Spec->splitpath($path);
    make_path($directory);
    open my $handle, '>:raw', $path or die "Unable to create fixture $path: $!";
    print {$handle} $bytes;
    close $handle or die "Unable to close fixture $path: $!";
    return;
}

sub invoke (%options) {
    my $stdout = '';
    my $stderr = '';
    open my $out, '>', \$stdout or die "Unable to capture stdout: $!";
    open my $err, '>', \$stderr or die "Unable to capture stderr: $!";

    my $client = $options{client} // RecordingUploadClient->new;
    my $factory_calls = 0;
    my $seen_connection;
    my $code = run(
        args   => [ $options{args}->@* ],
        env    => $options{env} // { BLOBS_CONNECTIONSTRING => $connection_string },
        stdout => $out,
        stderr => $err,
        ( exists $options{canonicalize} ? ( canonicalize => $options{canonicalize} ) : () ),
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

subtest 'uploads binary bytes with safe defaults' => sub {
    my $root = tempdir(CLEANUP => 1);
    my $body = "alpha\x00bytes\xff";
    write_bytes( File::Spec->catfile( $root, 'seed', 'alpha.txt' ), $body );

    my $result = invoke(
        args => [ '--data-root', $root, '--file', 'seed/alpha.txt' ],
    );

    is($result->{code}, 0, 'returns success after a confirmed upload');
    is($result->{seen_connection}, $connection_string, 'uses the resource connection string');
    is_deeply(
        $result->{client}->created,
        [ [ 'phase3-files', { if_not_exists => 1 } ] ],
        'creates the default container idempotently',
    );

    my $upload = $result->{client}->uploaded->[0];
    is($upload->[0], 'phase3-files', 'uploads to the default container');
    is($upload->[1], 'alpha.txt', 'defaults the Blob name to the basename');
    is($upload->[2], $body, 'preserves source bytes');
    is($upload->[3]{content_type}, 'text/plain', 'maps a conservative content type');
    is($upload->[3]{overwrite}, 1, 'overwrites by default');
    is(
        $result->{stdout},
        qq{container=phase3-files\nblob=alpha.txt\nbytes=12\netag="0xABC"\n},
        'prints only safe upload status fields',
    );
    unlike($result->{stdout}, qr/secret|alpha\x00bytes/, 'does not print credentials or content');
    is($result->{stderr}, '', 'does not print an error');
};

subtest 'supports fallback configuration and conditional creation' => sub {
    my $root = tempdir(CLEANUP => 1);
    write_bytes( File::Spec->catfile( $root, 'payload' ), 'data' );

    my $result = invoke(
        args => [
            '--data-root', $root,
            '--file',      'payload',
            '--container', 'custom-container',
            '--blob',      'nested/payload.bin',
            '--no-overwrite',
        ],
        env => { 'ConnectionStrings__blobs' => $connection_string },
    );

    is($result->{code}, 0, 'fallback connection string succeeds');
    is($result->{seen_connection}, $connection_string, 'uses the Aspire fallback name');
    my $upload = $result->{client}->uploaded->[0];
    is($upload->[0], 'custom-container', 'uses the explicit container');
    is($upload->[1], 'nested/payload.bin', 'uses the explicit Blob name');
    is($upload->[3]{content_type}, 'application/octet-stream', 'unknown extension uses binary');
    is($upload->[3]{overwrite}, 0, 'no-overwrite reaches the client');
};

subtest 'uploads an empty file without changing its body' => sub {
    my $root = tempdir(CLEANUP => 1);
    write_bytes( File::Spec->catfile( $root, 'empty.txt' ), '' );

    my $result = invoke(
        args => [ '--data-root', $root, '--file', 'empty.txt' ],
    );

    is($result->{code}, 0, 'empty file upload succeeds');
    is($result->{client}->uploaded->[0][2], '', 'empty body is preserved');
    like($result->{stdout}, qr/^bytes=0$/m, 'zero byte count is reported');
};

subtest 'rejects paths outside the data boundary before client creation' => sub {
    my $root = tempdir(CLEANUP => 1);
    my $outside = File::Spec->catfile( tempdir(CLEANUP => 1), 'outside.txt' );
    write_bytes($outside, 'outside');
    make_path( File::Spec->catdir( $root, 'directory' ) );

    my @cases = (
        [ 'absolute path', $outside, qr/must be relative/ ],
        [ 'parent traversal', '../outside.txt', qr/parent-directory/ ],
        [ 'missing file', 'missing.txt', qr/does not exist/ ],
        [ 'directory', 'directory', qr/regular file/ ],
    );

    for my $case (@cases) {
        my ( $label, $file, $message ) = @{$case};
        my $result = invoke(
            args => [ '--data-root', $root, '--file', $file ],
        );
        is($result->{code}, 2, "$label is a usage error");
        like($result->{stderr}, $message, "$label is explained");
        is($result->{factory_calls}, 0, "$label does not create a client");
    }

    my $link = File::Spec->catfile( $root, 'escape.txt' );
    SKIP: {
        skip 'symbolic links are unavailable', 3 unless symlink($outside, $link);
        my $result = invoke(
            args => [ '--data-root', $root, '--file', 'escape.txt' ],
        );
        is($result->{code}, 2, 'symlink escape is a usage error');
        like($result->{stderr}, qr/resolves outside/, 'symlink escape is explained');
        is($result->{factory_calls}, 0, 'symlink escape does not create a client');
    }

    write_bytes( File::Spec->catfile( $root, 'redirected.txt' ), 'placeholder' );
    my $canonical_root = Cwd::abs_path($root);
    my $result = invoke(
        args => [ '--data-root', $root, '--file', 'redirected.txt' ],
        canonicalize => sub ($path) {
            return File::Spec->canonpath($path) eq File::Spec->canonpath($root)
                ? $canonical_root
                : Cwd::abs_path($outside);
        },
    );
    is($result->{code}, 2, 'canonical escape is a usage error');
    like($result->{stderr}, qr/resolves outside/, 'canonical escape is explained');
    is($result->{factory_calls}, 0, 'canonical escape does not create a client');
};

subtest 'rejects oversized files before client creation' => sub {
    my $root = tempdir(CLEANUP => 1);
    write_bytes( File::Spec->catfile( $root, 'large.bin' ), '12345' );

    my $result = invoke(
        args => [ '--data-root', $root, '--file', 'large.bin' ],
        env  => {
            BLOBS_CONNECTIONSTRING              => $connection_string,
            AZURE_SDK_BLOB_MAX_PRINT_BYTES      => 4,
        },
    );

    is($result->{code}, 2, 'oversized input is a usage error');
    like($result->{stderr}, qr/exceeds/, 'size rejection is explained');
    is($result->{factory_calls}, 0, 'oversized input does not create a client');

    my $invalid = invoke(
        args => [ '--data-root', $root, '--file', 'large.bin' ],
        env  => {
            BLOBS_CONNECTIONSTRING              => $connection_string,
            AZURE_SDK_BLOB_MAX_PRINT_BYTES      => 'many',
        },
    );
    is($invalid->{code}, 2, 'invalid size limit is a usage error');
    like($invalid->{stderr}, qr/must be a positive integer/, 'invalid limit is explained');
    is($invalid->{factory_calls}, 0, 'invalid limit does not create a client');
};

subtest 'distinguishes missing configuration from upload failure' => sub {
    my $root = tempdir(CLEANUP => 1);
    write_bytes( File::Spec->catfile( $root, 'alpha.txt' ), 'alpha' );
    my @args = ( '--data-root', $root, '--file', 'alpha.txt' );

    my $missing = invoke(args => \@args, env => {});
    is($missing->{code}, 2, 'missing configuration returns usage exit code');
    like($missing->{stderr}, qr/No Blob connection string/, 'missing configuration is explained');

    my $failure = invoke(
        args   => \@args,
        client => RecordingUploadClient->new(failure => "failed with $connection_string\n"),
    );
    is($failure->{code}, 1, 'upload exception returns operational failure');
    is($failure->{stdout}, '', 'failed upload prints no success status');
    is($failure->{stderr}, "Blob upload failed\n", 'unexpected exception details are redacted');

    my $unconfirmed = invoke(
        args   => \@args,
        client => RecordingUploadClient->new(response => UploadResponse->new(status => 500)),
    );
    is($unconfirmed->{code}, 1, 'unconfirmed response returns operational failure');
    like($unconfirmed->{stderr}, qr/not confirmed/, 'unconfirmed response is explained');

    my $missing_etag = invoke(
        args   => \@args,
        client => RecordingUploadClient->new(response => UploadResponse->new(etag => undef)),
    );
    is($missing_etag->{code}, 1, 'missing ETag returns operational failure');
    like($missing_etag->{stderr}, qr/did not include an ETag/, 'missing ETag is explained');
};

subtest 'sanitizes status values' => sub {
    my $root = tempdir(CLEANUP => 1);
    write_bytes( File::Spec->catfile( $root, 'alpha.txt' ), 'alpha' );

    my $result = invoke(
        args   => [ '--data-root', $root, '--file', 'alpha.txt' ],
        client => RecordingUploadClient->new(
            response => UploadResponse->new(etag => "tag\nforged"),
        ),
    );

    is($result->{code}, 0, 'upload succeeds');
    like($result->{stdout}, qr/^etag=tag\?forged$/m, 'control characters cannot forge status lines');
};

done_testing();