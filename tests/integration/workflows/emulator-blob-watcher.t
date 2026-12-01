use v5.36;

use FindBin qw($Bin);
use lib "$Bin/../../../src/lib";

use File::Spec ();
use File::Temp qw(tempdir);
use IPC::Open3 qw(open3);
use Symbol qw(gensym);
use Test::More;

use Azure::SDK::Storage::Blobs;

plan skip_all => 'Run as the test-emulator-watcher Aspire resource.'
    unless $ENV{ASPIRE_INTEGRATION_TESTS};

my $connection_string = $ENV{BLOBS_CONNECTIONSTRING}
    // $ENV{'ConnectionStrings__blobs'};
die "Aspire did not inject a Blob connection string\n"
    unless defined $connection_string && length $connection_string;

my $watcher_script = File::Spec->rel2abs(
    '../../../apphosts/scripts/blob-watcher.pl',
    $Bin,
);
my $container = join '-', 'blob-watcher', time, $$;
my $blob = 'alpha-blob.txt';
my $initial = "watcher integration content $$\n";
my $temporary = tempdir(CLEANUP => 1);
my $checkpoint = File::Spec->catfile($temporary, 'processed.json');
my $client = Azure::SDK::Storage::Blobs->new(
    connection_string => $connection_string,
);
my $cleanup_needed = 0;

sub run_process (@command) {
    my $stderr = gensym;
    my $pid = open3( undef, my $stdout, $stderr, @command );
    binmode $stdout, ':raw';
    binmode $stderr, ':raw';

    local $/;
    my $stdout_bytes = <$stdout> // '';
    my $stderr_bytes = <$stderr> // '';
    waitpid $pid, 0;
    my $status = $?;

    return {
        code   => $status == -1 ? 255 : $status >> 8,
        stdout => $stdout_bytes,
        stderr => $stderr_bytes,
    };
}

sub run_watcher_once () {
    local $ENV{AZURE_SDK_MODULE_PATH} = '../../src/lib';
    local $ENV{AZURE_SDK_BLOB_CONTAINER} = $container;
    local $ENV{AZURE_SDK_BLOB_CHECKPOINT_FILE} = $checkpoint;
    local $ENV{AZURE_SDK_BLOB_ENDPOINT_IDENTITY} = "integration:$container";
    local $ENV{AZURE_SDK_BLOB_MAX_PRINT_BYTES} = 1024 * 1024;
    return run_process($^X, $watcher_script, '--once');
}

END {
    eval { $client->delete_container($container, if_exists => 1) }
        if $cleanup_needed;
}

$client->create_container($container);
$cleanup_needed = 1;
$client->upload_blob(
    $container,
    $blob,
    $initial,
    content_type => 'text/plain',
    overwrite    => 1,
);

my $first = run_watcher_once();
is($first->{code}, 0, 'first watcher pass succeeds against Azurite');
like($first->{stdout}, qr/\Q$initial\E/, 'first watcher pass prints Blob content');
like(
    $first->{stdout},
    qr/^blob-processed .* name=\Q$blob\E /m,
    'first watcher pass persists completion',
);

my $second = run_watcher_once();
is($second->{code}, 0, 'unchanged watcher pass succeeds against Azurite');
unlike($second->{stdout}, qr/^blob-content-begin /m, 'unchanged ETag is not printed again');

my $changed = "changed watcher content $$\n";
$client->upload_blob(
    $container,
    $blob,
    $changed,
    content_type => 'text/plain',
    overwrite    => 1,
);
my $third = run_watcher_once();
is($third->{code}, 0, 'overwrite watcher pass succeeds against Azurite');
like($third->{stdout}, qr/\Q$changed\E/, 'changed ETag is printed once');

my $all_output = join '', map { $_->{stdout}, $_->{stderr} } $first, $second, $third;
unlike($all_output, qr/\Q$connection_string\E/, 'watcher output omits the connection string');
my ($account_key) = $connection_string =~ /(?:\A|;)AccountKey=([^;]+)/i;
unlike($all_output, qr/\Q$account_key\E/, 'watcher output omits the account key')
    if defined $account_key && length $account_key;
unlike($all_output, qr/^Authorization:/mi, 'watcher output omits authorization headers');

my $deleted = $client->delete_container($container);
is($deleted->status, 202, 'watcher integration container deleted');
$cleanup_needed = 0;

done_testing();