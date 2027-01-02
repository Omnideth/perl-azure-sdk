package HttpOptInTestSupport;

use v5.36;
use Exporter qw(import);

our @EXPORT_OK = qw(load_http_opt_in_env);

sub load_http_opt_in_env (%options) {
    die "Run through the Aspire Storage HttpOptIn AppHost.\n"
        unless $ENV{ASPIRE_INTEGRATION_TESTS};

    my $connection_string = $ENV{TEST_STORAGE_CONNECTION_STRING};
    die "Aspire did not inject TEST_STORAGE_CONNECTION_STRING\n"
        unless defined $connection_string && length $connection_string;

    my $require_allow = exists $options{require_allow_http_endpoint}
        ? $options{require_allow_http_endpoint}
        : 1;
    my $allow_http_endpoint = $ENV{TEST_ALLOW_HTTP_ENDPOINT};
    if ($require_allow) {
        die "Aspire did not inject TEST_ALLOW_HTTP_ENDPOINT\n"
            unless defined $allow_http_endpoint && length $allow_http_endpoint;
    }

    return {
        connection_string   => $connection_string,
        allow_http_endpoint => $allow_http_endpoint,
    };
}

1;
