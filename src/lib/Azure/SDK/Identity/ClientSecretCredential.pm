use v5.36;
use feature 'class';
no warnings 'experimental::class';

use Azure::SDK::Core::SecretString;
use Azure::SDK::Core::TokenCredential;
use Azure::SDK::Identity::OAuthClient;
use Azure::SDK::Identity::TokenCache;

class Azure::SDK::Identity::ClientSecretCredential
    :isa(Azure::SDK::Core::TokenCredential) {
    use Carp qw(croak);
    use Scalar::Util qw(blessed);

    field $tenant_id                :param :reader = undef;
    field $client_id                :param :reader = undef;
    field $client_secret            :param = undef;
    field $authority_host           :param = undef;
    field $allow_loopback_authority :param = 0;
    field $transport                :param = undef;
    field $clock                    :param = undef;
    field $sleeper                  :param = undef;
    field $oauth_client             :param = undef;
    field $cache                    :param = undef;

    ADJUST {
        croak 'ClientSecretCredential requires a valid ASCII tenant_id'
            unless defined $tenant_id
            && !ref $tenant_id
            && $tenant_id =~ /\A[A-Za-z0-9.-]+\z/
            && $tenant_id !~ /\.\./;
        croak 'ClientSecretCredential requires a non-empty client_id'
            unless defined $client_id
            && !ref $client_id
            && length $client_id
            && $client_id !~ /[\x00-\x1f\x7f\s]/;

        if (blessed($client_secret) && $client_secret->isa('Azure::SDK::Core::SecretString')) {
            my $raw = $client_secret->reveal;
            croak 'ClientSecretCredential requires a non-empty client_secret'
                unless defined $raw && length $raw;
        }
        elsif (defined $client_secret && !ref $client_secret && length $client_secret) {
            $client_secret = Azure::SDK::Core::SecretString->new(value => $client_secret);
        }
        else {
            croak 'ClientSecretCredential requires a non-empty client_secret';
        }

        $clock //= sub { time };
        $cache //= Azure::SDK::Identity::TokenCache->new(clock => $clock);
        $oauth_client //= Azure::SDK::Identity::OAuthClient->new(
            authority_host           => $authority_host,
            allow_loopback_authority => $allow_loopback_authority,
            transport                => $transport,
            clock                    => $clock,
            sleeper                  => $sleeper,
        );
    }

    method get_token ($context) {
        croak 'ClientSecretCredential->get_token requires a TokenRequestContext'
            unless blessed($context) && $context->isa('Azure::SDK::Core::TokenRequestContext');

        my $cached = $cache->get($context);
        return $cached if defined $cached;

        my $token = $oauth_client->request_token(
            tenant_id       => $context->tenant_id // $tenant_id,
            client_id       => $client_id,
            client_secret   => $client_secret,
            context         => $context,
            credential_name => 'ClientSecretCredential',
        );
        $cache->set($context, $token);
        return $token;
    }
}

1;

__END__

=encoding utf8

=head1 NAME

Azure::SDK::Identity::ClientSecretCredential - Entra service-principal client-secret credential

=head1 DESCRIPTION

Acquires and caches Microsoft Entra OAuth 2.0 access tokens using
C<grant_type=client_credentials> and a L<Azure::SDK::Core::SecretString>-wrapped
client secret.

=cut
