use v5.36;

use FindBin qw($Bin);
use lib "$Bin/../../../src/lib";

use File::Spec ();
use IPC::Open3 qw(open3);
use Symbol qw(gensym);
use Test::More;

use Azure::SDK::Storage::Blobs;

plan skip_all => 'Run as the test-emulator-manual-reader Aspire resource.'
    unless $ENV{ASPIRE_INTEGRATION_TESTS};

my $connection_string = $ENV{BLOBS_CONNECTIONSTRING}
    // $ENV{'ConnectionStrings__blobs'};
die "Aspire did not inject a Blob connection string\n"
    unless defined $connection_string && length $connection_string;

my $manual_script = File::Spec->rel2abs(
    '../../manual/blob-test.pl',
    $Bin,
);
my $container = join '-', 'blob-manual', time, $$;
my $blob = 'alpha-blob.txt';
my $body = "manual reader integration content $$\n";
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

END {
    eval { $client->delete_container($container, if_exists => 1) }
        if $cleanup_needed;
}

$client->create_container($container);
$cleanup_needed = 1;
$client->upload_blob(
    $container,
    $blob,
    $body,
    content_type => 'text/plain',
    overwrite    => 1,
);

local $ENV{AZURE_SDK_MODULE_PATH} = '../../src/lib';
my $manual = run_process(
    $^X,
    $manual_script,
    '--container',
    $container,
    '--blob',
    $blob,
);
is($manual->{code}, 0, 'manual reader succeeds against Azurite');
like($manual->{stdout}, qr/\Q$body\E/, 'manual reader prints exact Blob content');

my $all_output = $manual->{stdout} . $manual->{stderr};
unlike($all_output, qr/\Q$connection_string\E/, 'manual reader output omits the connection string');
my ($account_key) = $connection_string =~ /(?:\A|;)AccountKey=([^;]+)/i;
unlike($all_output, qr/\Q$account_key\E/, 'manual reader output omits the account key')
    if defined $account_key && length $account_key;
unlike($all_output, qr/^Authorization:/mi, 'manual reader output omits authorization headers');

my $deleted = $client->delete_container($container);
is($deleted->status, 202, 'manual-reader integration container deleted');
$cleanup_needed = 0;

done_testing();