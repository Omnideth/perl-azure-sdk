use v5.36;
use feature 'class';
no warnings 'experimental::class';

use Azure::SDK::Core::TokenCredential;
use Azure::SDK::Identity::AuthenticationFailedError;
use Azure::SDK::Identity::ClientSecretCredential;
use Azure::SDK::Identity::CredentialUnavailableError;

class Azure::SDK::Identity::EnvironmentCredential
    :isa(Azure::SDK::Core::TokenCredential) {
    use Carp qw(croak);
    use Scalar::Util qw(blessed);

    field $env                      :param = undef;
    field $allow_loopback_authority :param = 0;
    field $transport                :param = undef;
    field $clock                    :param = undef;
    field $sleeper                  :param = undef;
    field $oauth_client             :param = undef;
    field $cache                    :param = undef;

    field $delegate                 = undef;

    ADJUST {
        if (defined $env) {
            croak 'EnvironmentCredential env must be a hashref'
                unless ref $env eq 'HASH';
        }
    }

    method get_token ($context) {
        croak 'EnvironmentCredential->get_token requires a TokenRequestContext'
            unless blessed($context) && $context->isa('Azure::SDK::Core::TokenRequestContext');

        my $source = defined $env ? $env : \%ENV;

        my $cert_path = $source->{AZURE_CLIENT_CERTIFICATE_PATH};
        if (_has_value($cert_path)) {
            Azure::SDK::Identity::AuthenticationFailedError->new(
                message         => 'EnvironmentCredential cannot use AZURE_CLIENT_CERTIFICATE_PATH in v1: '
                    . 'ClientCertificateCredential is deferred to Phase 2 because Perl lacks a stdlib '
                    . 'X.509/PKCS#12 API and evaluation is ongoing for the smallest dependency to add',
                code            => 'UnsupportedCertificateCredential',
                credential_name => 'EnvironmentCredential',
            )->throw;
        }

        my $tenant_id      = $source->{AZURE_TENANT_ID};
        my $client_id      = $source->{AZURE_CLIENT_ID};
        my $client_secret  = $source->{AZURE_CLIENT_SECRET};
        my $authority_host = $source->{AZURE_AUTHORITY_HOST};

        if (!_has_value($client_secret)) {
            Azure::SDK::Identity::CredentialUnavailableError->new(
                message         => 'EnvironmentCredential unavailable: AZURE_CLIENT_SECRET is not configured',
                code            => 'CredentialUnavailable',
                credential_name => 'EnvironmentCredential',
            )->throw;
        }

        if (!_has_value($tenant_id) || !_has_value($client_id)) {
            Azure::SDK::Identity::AuthenticationFailedError->new(
                message         => 'EnvironmentCredential configuration incomplete: AZURE_CLIENT_SECRET requires both AZURE_TENANT_ID and AZURE_CLIENT_ID',
                code            => 'IncompleteConfiguration',
                credential_name => 'EnvironmentCredential',
            )->throw;
        }

        $delegate //= Azure::SDK::Identity::ClientSecretCredential->new(
            tenant_id                => $tenant_id,
            client_id                => $client_id,
            client_secret            => $client_secret,
            authority_host           => _has_value($authority_host) ? $authority_host : undef,
            allow_loopback_authority => $allow_loopback_authority,
            transport                => $transport,
            clock                    => $clock,
            sleeper                  => $sleeper,
            oauth_client             => $oauth_client,
            cache                    => $cache,
        );

        return $delegate->get_token($context);
    }

    sub _has_value ($value) {
        return defined $value && !ref $value && length $value ? 1 : 0;
    }
}

1;

__END__

=encoding utf8

=head1 NAME

Azure::SDK::Identity::EnvironmentCredential - service-principal credential from environment variables

=head1 DESCRIPTION

Configures L<Azure::SDK::Identity::ClientSecretCredential> from
C<AZURE_TENANT_ID>, C<AZURE_CLIENT_ID>, C<AZURE_CLIENT_SECRET>, and optional
C<AZURE_AUTHORITY_HOST>. Leaves C<AZURE_FEDERATED_TOKEN_FILE> to
L<Azure::SDK::Identity::WorkloadIdentityCredential>. Fails fast with
L<Azure::SDK::Identity::AuthenticationFailedError> if
C<AZURE_CLIENT_CERTIFICATE_PATH> is set in v1 rather than silently falling
through in C<DefaultCredential>.

=cut
