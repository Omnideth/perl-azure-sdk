use v5.36;

use FindBin qw($Bin);
use lib "$Bin/../../../src/lib", $Bin;

use Test::More;
use Azure::SDK::AppConfiguration;
use Azure::SDK::Core::ClientOptions;
use AppConfigurationTestSupport qw(run_app_configuration_test);

plan skip_all => 'Run as the manual test-03-portal-visual-check resource.'
    unless $ENV{ASPIRE_INTEGRATION_TESTS};
die "App Configuration visual check requires live mode\n"
    unless ($ENV{AZURE_SDK_TEST_MODE} // '') eq 'live';

my $connection_string = $ENV{CONFIGURATION_CONNECTIONSTRING};
$connection_string = $ENV{'ConnectionStrings__configuration'}
    unless defined $connection_string && length $connection_string;
die "Aspire did not inject an App Configuration connection string\n"
    unless defined $connection_string && length $connection_string;

my $client = Azure::SDK::AppConfiguration->new(
    connection_string => $connection_string,
    options => Azure::SDK::Core::ClientOptions->new(max_retries => 0),
);
my $endpoint = $client->connection->endpoint;
die "Visual check requires a disposable public HTTPS App Configuration store\n"
    unless $endpoint =~ m{\Ahttps://perlsdklive(?:[a-z0-9-]{0,38}[a-z0-9])?\.azconfig\.io(?::443)?\z}i;

my $key = join ':', 'perl-sdk-visual', time, $$;
my $label = 'visual';
my $value = 'Perl Azure SDK App Configuration visual verification';

print "Visual store: $endpoint\n";
print "Retained key: $key\n";
print "Retained label: $label\n";
print "Expected value: $value\n";

run_app_configuration_test($connection_string, sub {
    my $created = $client->set_configuration_setting(
        $key,
        $value,
        label => $label,
        content_type => 'text/plain',
        tags => { suite => 'visual-check' },
        if_none_match => '*',
    );
    is($created->key, $key, 'visual key created');
    is($created->label, $label, 'visual label returned');
    ok(defined $created->etag && length $created->etag, 'visual write returns ETag');

    my $retrieved = $client->get_configuration_setting($key, label => $label);
    is($retrieved->value, $value, 'visual value round-trips');
    is($retrieved->content_type, 'text/plain', 'visual content type round-trips');
    my $settings = $client->list_all_configuration_settings(
        key_filter => $key,
        label_filter => $label,
    );
    is(scalar @{$settings}, 1, 'one visual key-value is queryable');
});

done_testing();
