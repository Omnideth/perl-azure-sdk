#!/usr/bin/env perl

use v5.36;

use FindBin qw($Bin);
use File::Spec ();

our $ConfiguredSdkPath;
our $ResolvedSdkPath;

BEGIN {
    $ConfiguredSdkPath = $ENV{AZURE_SDK_MODULE_PATH} // '../../src/lib';
    $ResolvedSdkPath = File::Spec->file_name_is_absolute($ConfiguredSdkPath)
        ? $ConfiguredSdkPath
        : File::Spec->rel2abs($ConfiguredSdkPath, $Bin);

    require lib;
    lib->import($ResolvedSdkPath);
}

use Azure::SDK;
use Azure::SDK::Core;

sub env_status ($value) {
    return defined $value && length $value ? '<set>' : '<unset>';
}

my $sdk = Azure::SDK->new();
my $blob_endpoint = $ENV{AZURE_STORAGE_BLOB_ENDPOINT} // $ENV{BLOBS_URI};
my $core = Azure::SDK::Core->new(endpoint => $blob_endpoint);
my $seed_file = $ENV{AZURE_SDK_BLOB_SEED_FILE};
my $resolved_seed_file = defined $seed_file && length $seed_file
    ? (
        File::Spec->file_name_is_absolute($seed_file)
            ? $seed_file
            : File::Spec->rel2abs($seed_file, $Bin)
    )
    : undef;
my $seed_file_exists = defined $resolved_seed_file && -f $resolved_seed_file ? 1 : 0;

print "Azure::SDK Aspire live harness\n";
print 'sdk=' . $sdk->name() . "\n";
print 'test-mode=' . ($ENV{AZURE_SDK_TEST_MODE} // 'emulator') . "\n";
print 'test-suite=' . ($ENV{AZURE_SDK_TEST_SUITE} // 'smoke') . "\n";
print 'AZURE_SDK_MODULE_PATH=' . $ConfiguredSdkPath . "\n";
print 'AZURE_SDK_MODULE_PATH_RESOLVED=' . $ResolvedSdkPath . "\n";

for my $name (qw(
    AZURE_STORAGE_CONNECTION_STRING
    AZURE_STORAGE_BLOB_ENDPOINT
    BLOBS_CONNECTIONSTRING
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
    print $name . '=' . env_status($ENV{$name}) . "\n";
}

print 'core-endpoint=' . env_status($core->endpoint()) . "\n";
print 'seed-file-exists=' . ($seed_file_exists ? '<set>' : '<unset>') . "\n";

exit 0;