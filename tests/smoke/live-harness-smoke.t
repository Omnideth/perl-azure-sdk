use v5.36;

use FindBin qw($Bin);
use Cwd qw(getcwd);
use File::Spec ();
use File::Temp qw(tempdir);
use Test::More;

my $script = "$Bin/../../apphosts/scripts/live-harness.pl";
my $seed_file = File::Spec->rel2abs("$Bin/../../data/seed/blob/alpha-blob.txt");
local $ENV{AZURE_STORAGE_CONNECTION_STRING} = 'DefaultEndpointsProtocol=https;AccountName=demo;AccountKey=super-secret-key';
local $ENV{AZURE_STORAGE_BLOB_ENDPOINT} = 'https://example.blob.core.windows.net/?sig=secret-sas';
local $ENV{BLOBS_CONNECTIONSTRING} = 'DefaultEndpointsProtocol=https;AccountName=demo;AccountKey=another-secret-key';
local $ENV{QUEUES_CONNECTIONSTRING} = 'DefaultEndpointsProtocol=https;AccountName=demo;AccountKey=queue-secret-key';
local $ENV{'ConnectionStrings__queues'} = 'AccountName=demo;AccountKey=queue-fallback-secret';
local $ENV{TABLES_CONNECTIONSTRING} = 'AccountName=demo;AccountKey=table-secret-key';
local $ENV{'ConnectionStrings__tables'} = 'AccountName=demo;AccountKey=table-fallback-secret';
local $ENV{CONFIGURATION_CONNECTIONSTRING} = 'Endpoint=https://perlsdkliveconfig.azconfig.io;Id=probe;Secret=synthetic-config-secret';
local $ENV{'ConnectionStrings__configuration'} = 'Endpoint=https://perlsdkliveconfig.azconfig.io;Id=fallback;Secret=synthetic-fallback-secret';
local $ENV{BLOBS_URI} = 'https://example.blob.core.windows.net/?sig=another-secret-sas';
local $ENV{AZURE_SDK_BLOB_SEED_FILE} = $seed_file;
local $ENV{AZURE_COSMOS_ENDPOINT} = 'https://example.documents.azure.com:443/?token=secret-token';
local $ENV{AZURE_SERVICEBUS_ENDPOINT} = 'sb://example.servicebus.windows.net/?SharedAccessSignature=secret-signature';

my $command = qq{"$^X" "$script" 2>&1};
my $output = `$command`;
my $exit_code = $? >> 8;

is($exit_code, 0, 'the Aspire live harness script runs without Azure resources wired');
like($output, qr/AZURE_STORAGE_CONNECTION_STRING=<set>/, 'connection strings are reported as configured without exposing the value');
like($output, qr/AZURE_STORAGE_BLOB_ENDPOINT=<set>/, 'blob endpoints are reported as configured without exposing the value');
like($output, qr/BLOBS_CONNECTIONSTRING=<set>/, 'Aspire blob connection strings are reported as configured without exposing the value');
like($output, qr/^QUEUES_CONNECTIONSTRING=<set>$/m, 'Queue connection strings are reported as configured without exposing the value');
like($output, qr/^ConnectionStrings__queues=<set>$/m, 'Queue fallback connection strings are reported as configured without exposing the value');
like($output, qr/^TABLES_CONNECTIONSTRING=<set>$/m, 'Table connection strings are reported without exposing the value');
like($output, qr/^ConnectionStrings__tables=<set>$/m, 'Table fallback connection strings are reported without exposing the value');
like($output, qr/^CONFIGURATION_CONNECTIONSTRING=<set>$/m, 'App Configuration connection strings are reported without exposing the value');
like($output, qr/^ConnectionStrings__configuration=<set>$/m, 'App Configuration fallback strings are reported without exposing the value');
like($output, qr/BLOBS_URI=<set>/, 'Aspire blob endpoints are reported as configured without exposing the value');
like($output, qr/AZURE_SDK_BLOB_SEED_FILE=<set>/, 'seed blob file path is reported as configured without exposing file contents');
like($output, qr/AZURE_COSMOS_ENDPOINT=<set>/, 'cosmos endpoints are reported as configured without exposing the value');
like($output, qr/AZURE_SERVICEBUS_ENDPOINT=<set>/, 'service bus endpoints are reported as configured without exposing the value');
like($output, qr/core-endpoint=<set>/, 'the derived core endpoint is redacted too');
like($output, qr/seed-file-exists=<set>/, 'seed blob file is present for repeatable smoke runs');
unlike($output, qr/\Q$ENV{AZURE_STORAGE_CONNECTION_STRING}\E/, 'the raw connection string is not printed');
unlike($output, qr/\Q$ENV{AZURE_STORAGE_BLOB_ENDPOINT}\E/, 'the raw blob endpoint is not printed');
unlike($output, qr/\Q$ENV{BLOBS_CONNECTIONSTRING}\E/, 'the raw Aspire blob connection string is not printed');
unlike($output, qr/\Q$ENV{QUEUES_CONNECTIONSTRING}\E/, 'the raw Queue connection string is not printed');
unlike($output, qr/\Q$ENV{'ConnectionStrings__queues'}\E/, 'the raw Queue fallback connection string is not printed');
unlike($output, qr/\Q$ENV{TABLES_CONNECTIONSTRING}\E/, 'the raw Table connection string is not printed');
unlike($output, qr/\Q$ENV{'ConnectionStrings__tables'}\E/, 'the raw Table fallback connection string is not printed');
unlike($output, qr/\Q$ENV{CONFIGURATION_CONNECTIONSTRING}\E/, 'the raw App Configuration connection string is not printed');
unlike($output, qr/\Q$ENV{'ConnectionStrings__configuration'}\E/, 'the raw App Configuration fallback connection string is not printed');
unlike($output, qr/\Q$ENV{BLOBS_URI}\E/, 'the raw Aspire blob endpoint is not printed');
unlike($output, qr/\QSometimes there's a crack in the blob that I can peer through to read it for what it really is.\E/, 'seed file content is not echoed by the harness');
unlike($output, qr/\Q$ENV{AZURE_COSMOS_ENDPOINT}\E/, 'the raw cosmos endpoint is not printed');
unlike($output, qr/\Q$ENV{AZURE_SERVICEBUS_ENDPOINT}\E/, 'the raw service bus endpoint is not printed');

subtest 'resolves SDK and seed paths from the relocated script directory' => sub {
    local $ENV{AZURE_SDK_MODULE_PATH};
    local $ENV{PERL5LIB};
    delete $ENV{AZURE_SDK_MODULE_PATH};
    delete $ENV{PERL5LIB};
    local $ENV{AZURE_SDK_BLOB_SEED_FILE} = '../../data/seed/blob/alpha-blob.txt';

    my $original_directory = getcwd();
    my $working_directory = tempdir(CLEANUP => 1);
    chdir $working_directory or die "Unable to enter temporary directory: $!";
    my $relocated_output = `$command`;
    my $relocated_exit_code = $? >> 8;
    chdir $original_directory or die "Unable to restore working directory: $!";

    is($relocated_exit_code, 0, 'loads SDK modules without an inherited library path');
    like($relocated_output, qr/^seed-file-exists=<set>$/m, 'resolves the relative seed path independently of the working directory');
};

done_testing();