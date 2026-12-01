use v5.36;

use FindBin qw($Bin);
use lib "$Bin/../../../src/lib", $Bin;

use Test::More;

use Azure::SDK::AppConfiguration;
use AppConfigurationTestSupport qw(run_app_configuration_test);

plan skip_all => 'Run as the test-02-config-crud-and-paging Aspire resource.'
    unless $ENV{ASPIRE_INTEGRATION_TESTS};

my $connection_string = $ENV{CONFIGURATION_CONNECTIONSTRING};
$connection_string = $ENV{'ConnectionStrings__configuration'}
    unless defined $connection_string && length $connection_string;
die "Aspire did not inject an App Configuration connection string\n"
    unless defined $connection_string && length $connection_string;

my $prefix = join ':', 'phase5-integration', time, $$;
my $mode = $ENV{AZURE_SDK_TEST_MODE} // 'emulator';
die "Unsupported App Configuration test mode\n" unless $mode =~ /\A(?:emulator|live)\z/;
my $label = $mode;
my @keys = map { "$prefix:$_" } qw(alpha beta);
my $client = Azure::SDK::AppConfiguration->new(
    connection_string => $connection_string,
);
die "App Configuration connection string does not match the requested test mode\n"
    if $client->connection->is_emulator != ($mode eq 'emulator');
my %cleanup_needed;

END {
    for my $key (keys %cleanup_needed) {
        my $cleaned = eval {
            $client->delete_configuration_setting(
                $key,
                label     => $label,
                if_exists => 1,
            );
            1;
        };
        warn "App Configuration cleanup failed for $key\n" unless $cleaned;
    }
}

run_app_configuration_test($connection_string, sub {
    $cleanup_needed{$keys[0]} = 1;
    my $first = $client->set_configuration_setting(
        $keys[0],
        'first value',
        label         => $label,
        content_type  => 'text/plain',
        tags          => { suite => 'integration' },
        if_none_match => '*',
    );
    is($first->key, $keys[0], 'App Configuration creates first key-value');
    is($first->label, $label, 'label round-trips');
    is($first->content_type, 'text/plain', 'content type round-trips');
    is_deeply($first->tags, { suite => 'integration' }, 'tags round-trip');
    ok(defined $first->etag && length $first->etag, 'create returns opaque ETag');

    my $retrieved = $client->get_configuration_setting($keys[0], label => $label);
    is($retrieved->value, 'first value', 'get returns stored value');
    is($retrieved->etag, $first->etag, 'get preserves current ETag');

    is(
        $client->get_configuration_setting(
            $keys[0],
            label         => $label,
            if_none_match => $retrieved->etag,
        ),
        undef,
        'matching cache validator returns no model',
    );

    my $updated = $client->set_configuration_setting(
        $keys[0],
        'updated value',
        label    => $label,
        if_match => $retrieved->etag,
    );
    is($updated->value, 'updated value', 'conditional update succeeds');
    isnt($updated->etag, $retrieved->etag, 'conditional update refreshes ETag');

    eval {
        $client->set_configuration_setting(
            $keys[0],
            'stale update',
            label    => $label,
            if_match => $retrieved->etag,
        );
    };
    my $stale_error = $@;
    isa_ok($stale_error, 'Azure::SDK::Core::Error');
    is($stale_error->status, 412, 'stale ETag fails with precondition status');

    $cleanup_needed{$keys[1]} = 1;
    my $second = $client->set_configuration_setting(
        $keys[1],
        'second value',
        label         => $label,
        if_none_match => '*',
    );
    is($second->key, $keys[1], 'App Configuration creates second key-value');

    my $pager = $client->list_configuration_settings_pager(
        key_filter   => "$prefix*",
        label_filter => $label,
    );
    is($pager->next_item->key, $keys[0], 'filtered listing returns first key');
    ok(defined $pager->continuation_token, 'emulator returns relative continuation')
        if $mode eq 'emulator';
    is($pager->next_item->key, $keys[1], 'listing returns second key');
    is($pager->next_item, undef, 'listing follows possible empty terminal page');

    my $labels = $client->list_all_labels(name_filter => $label);
    my @unexpected_labels = grep { $_->name ne $label } @{$labels};
    ok(
        @{$labels} && !@unexpected_labels,
        'typed label filtering returns only the integration label',
    );

    for my $key (@keys) {
        my $current = $client->get_configuration_setting($key, label => $label);
        my $deleted = $client->delete_configuration_setting(
            $key,
            label    => $label,
            if_match => $current->etag,
        );
        ok(
            !defined $deleted || $deleted->key eq $key,
            "conditional delete succeeds for $key",
        );
        my $absent = $client->get_configuration_setting(
            $key,
            label     => $label,
            if_exists => 1,
        );
        is($absent, undef, "deleted key is absent for $key");
        delete $cleanup_needed{$key} unless defined $absent;
    }
});

done_testing();