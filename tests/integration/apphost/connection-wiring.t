use v5.36;

use FindBin qw($Bin);
use Test::More;

plan skip_all => 'Run as the test-01-connection-wiring Aspire resource.'
    unless $ENV{ASPIRE_INTEGRATION_TESTS};

my $service = $ENV{AZURE_SDK_TEST_SERVICE} // 'blob';
my %connection_names = (
    blob  => [qw(BLOBS_CONNECTIONSTRING ConnectionStrings__blobs)],
    queue => [qw(QUEUES_CONNECTIONSTRING ConnectionStrings__queues)],
    table => [qw(TABLES_CONNECTIONSTRING ConnectionStrings__tables)],
    configuration => [qw(CONFIGURATION_CONNECTIONSTRING ConnectionStrings__configuration)],
);
die "Unsupported AppHost harness service\n" unless exists $connection_names{$service};
my ($direct, $fallback) = $connection_names{$service}->@*;

my $script = "$Bin/../../../apphosts/scripts/live-harness.pl";
my $command = qq{"$^X" "$script" 2>&1};
my $output = `$command`;
my $exit_code = $? >> 8;

is($exit_code, 0, 'AppHost harness script runs in integration mode');
like($ENV{AZURE_SDK_TEST_MODE} // '', qr/\A(?:emulator|live)\z/, 'AppHost provides a supported mode marker');
like($output, qr/^test-mode=\Q$ENV{AZURE_SDK_TEST_MODE}\E\r?$/m, 'harness receives the AppHost mode');
ok(
    length($ENV{$direct} // $ENV{$fallback} // ''),
    'AppHost injects the ' . ucfirst($service) . ' connection string',
);
if ($service eq 'blob') {
    ok(
        defined $ENV{AZURE_SDK_BLOB_SEED_FILE} && length $ENV{AZURE_SDK_BLOB_SEED_FILE},
        'AppHost injects the Blob seed path',
    );
}

for my $name (qw(
    AZURE_STORAGE_CONNECTION_STRING
    AZURE_STORAGE_BLOB_ENDPOINT
    BLOBS_CONNECTIONSTRING
    ConnectionStrings__blobs
    QUEUES_CONNECTIONSTRING
    ConnectionStrings__queues
    TABLES_CONNECTIONSTRING
    ConnectionStrings__tables
    CONFIGURATION_CONNECTIONSTRING
    ConnectionStrings__configuration
    BLOBS_URI
    AZURE_SDK_BLOB_SEED_FILE
    AZURE_COSMOS_ENDPOINT
    AZURE_SERVICEBUS_ENDPOINT
)) {
    my $value = $ENV{$name};
    next unless defined $value && length $value;

    unlike($output, qr/\Q$value\E/, "$name is not echoed by the AppHost harness");
}

done_testing();