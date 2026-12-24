use v5.36;
use feature 'class';
no warnings 'experimental::class';

use Azure::SDK::Core::SecretString;
use Azure::SDK::Core::TokenCredential;
use Azure::SDK::Identity::AuthenticationFailedError;
use Azure::SDK::Identity::CredentialUnavailableError;
use Azure::SDK::Identity::OAuthClient;
use Azure::SDK::Identity::TokenCache;

class Azure::SDK::Identity::WorkloadIdentityCredential
    :isa(Azure::SDK::Core::TokenCredential) {
    use Carp qw(croak);
    use Scalar::Util qw(blessed);

    field $env                      :param = undef;
    field $tenant_id                :param :reader = undef;
    field $client_id                :param :reader = undef;
    field $token_file_path          :param :reader = undef;
    field $authority_host           :param = undef;
    field $allow_loopback_authority :param = 0;
    field $transport                :param = undef;
    field $clock                    :param = undef;
    field $sleeper                  :param = undef;
    field $oauth_client             :param = undef;
    field $cache                    :param = undef;
    field $max_token_file_bytes     :param :reader = 64 * 1024;
    field $file_cache_ttl           :param :reader = 300;
    field $pid_provider             :param = undef;

    field $cached_assertion         = undef;
    field $assertion_loaded_at      = undef;
    field $assertion_pid            = undef;

    ADJUST {
        my $source = defined $env ? $env : \%ENV;
        croak 'WorkloadIdentityCredential env must be a hashref'
            unless ref $source eq 'HASH';

        $tenant_id       //= $source->{AZURE_TENANT_ID};
        $client_id       //= $source->{AZURE_CLIENT_ID};
        $token_file_path //= $source->{AZURE_FEDERATED_TOKEN_FILE};
        $authority_host  //= $source->{AZURE_AUTHORITY_HOST};

        croak 'WorkloadIdentityCredential max_token_file_bytes must be a positive integer'
            unless defined $max_token_file_bytes && $max_token_file_bytes =~ /\A[1-9]\d*\z/;
        croak 'WorkloadIdentityCredential file_cache_ttl must be a non-negative integer'
            unless defined $file_cache_ttl && $file_cache_ttl =~ /\A\d+\z/;

        $clock        //= sub { time };
        $pid_provider //= sub { $$ };
        croak 'WorkloadIdentityCredential pid_provider must be a coderef'
            unless ref $pid_provider eq 'CODE';
        $assertion_pid = $pid_provider->();
        $cache //= Azure::SDK::Identity::TokenCache->new(
            clock        => $clock,
            pid_provider => $pid_provider,
        );
        if (!defined $oauth_client && _has_value($tenant_id) && _has_value($client_id) && _has_value($token_file_path)) {
            $oauth_client = Azure::SDK::Identity::OAuthClient->new(
                authority_host           => _has_value($authority_host) ? $authority_host : undef,
                allow_loopback_authority => $allow_loopback_authority,
                transport                => $transport,
                clock                    => $clock,
                sleeper                  => $sleeper,
            );
        }
    }

    method get_token ($context) {
        croak 'WorkloadIdentityCredential->get_token requires a TokenRequestContext'
            unless blessed($context) && $context->isa('Azure::SDK::Core::TokenRequestContext');

        my $has_tenant = _has_value($tenant_id);
        my $has_client = _has_value($client_id);
        my $has_file   = _has_value($token_file_path);

        if (!$has_file) {
            Azure::SDK::Identity::CredentialUnavailableError->new(
                message         => 'WorkloadIdentityCredential unavailable: AZURE_FEDERATED_TOKEN_FILE is not configured',
                code            => 'CredentialUnavailable',
                credential_name => 'WorkloadIdentityCredential',
            )->throw;
        }
        if (!$has_tenant || !$has_client) {
            Azure::SDK::Identity::AuthenticationFailedError->new(
                message         => 'WorkloadIdentityCredential configuration incomplete: AZURE_FEDERATED_TOKEN_FILE requires both AZURE_TENANT_ID and AZURE_CLIENT_ID',
                code            => 'IncompleteConfiguration',
                credential_name => 'WorkloadIdentityCredential',
            )->throw;
        }

        my $cached = $cache->get($context);
        return $cached if defined $cached;

        $oauth_client //= Azure::SDK::Identity::OAuthClient->new(
            authority_host           => _has_value($authority_host) ? $authority_host : undef,
            allow_loopback_authority => $allow_loopback_authority,
            transport                => $transport,
            clock                    => $clock,
            sleeper                  => $sleeper,
        );

        my $assertion = $self->_read_assertion(defined $context->claims ? 1 : 0);
        my $token = $oauth_client->request_token(
            tenant_id        => $context->tenant_id // $tenant_id,
            client_id        => $client_id,
            client_assertion => $assertion,
            context          => $context,
            credential_name  => 'WorkloadIdentityCredential',
        );
        $cache->set($context, $token);
        return $token;
    }

    method _read_assertion ($force_reload = 0) {
        my $current_pid = $pid_provider->();
        if ($current_pid != $assertion_pid) {
            $cached_assertion    = undef;
            $assertion_loaded_at = undef;
            $assertion_pid       = $current_pid;
        }

        my $now = $clock->();
        if (!$force_reload
            && defined $cached_assertion
            && defined $assertion_loaded_at
            && $file_cache_ttl > 0
            && $now < $assertion_loaded_at + $file_cache_ttl)
        {
            return $cached_assertion;
        }

        # Symlinks are intentionally permitted: Kubernetes projected
        # ServiceAccount token volumes rotate files via ..data symlinks.
        open my $fh, '<:raw', $token_file_path
            or Azure::SDK::Identity::AuthenticationFailedError->new(
                message         => 'WorkloadIdentityCredential could not open federated token file',
                code            => 'TokenFileUnreadable',
                credential_name => 'WorkloadIdentityCredential',
            )->throw;

        my $buf = '';
        my $bytes_read = read($fh, $buf, $max_token_file_bytes + 1);
        close $fh;

        if (!defined $bytes_read) {
            Azure::SDK::Identity::AuthenticationFailedError->new(
                message         => 'WorkloadIdentityCredential failed reading federated token file',
                code            => 'TokenFileUnreadable',
                credential_name => 'WorkloadIdentityCredential',
            )->throw;
        }
        if ($bytes_read > $max_token_file_bytes) {
            Azure::SDK::Identity::AuthenticationFailedError->new(
                message         => "WorkloadIdentityCredential federated token file exceeds maximum size of $max_token_file_bytes bytes",
                code            => 'TokenFileTooLarge',
                credential_name => 'WorkloadIdentityCredential',
            )->throw;
        }

        $buf =~ s/\A\s+|\s+\z//g;
        if (!length $buf || $buf =~ /[\x00-\x1f\x7f\s]/) {
            Azure::SDK::Identity::AuthenticationFailedError->new(
                message         => 'WorkloadIdentityCredential federated token file is empty or malformed',
                code            => 'TokenFileMalformed',
                credential_name => 'WorkloadIdentityCredential',
            )->throw;
        }

        $cached_assertion    = Azure::SDK::Core::SecretString->new(value => $buf);
        $assertion_loaded_at = $now;
        return $cached_assertion;
    }

    sub _has_value ($value) {
        return defined $value && !ref $value && length $value ? 1 : 0;
    }
}

1;

__END__

=encoding utf8

=head1 NAME

Azure::SDK::Identity::WorkloadIdentityCredential - Entra OIDC workload-identity credential

=head1 DESCRIPTION

Exchanges a projected external OIDC token file (C<AZURE_FEDERATED_TOKEN_FILE>,
for example Kubernetes ServiceAccount token volumes) for a Microsoft Entra
access token via C<jwt-bearer> client assertion. Permits symlinks so Kubernetes
C<..data> rotations work, enforces a 64 KiB read cap, caches file contents for
5 minutes (invalidated on C<fork()>), and wraps assertions in
L<Azure::SDK::Core::SecretString>.

=cut
