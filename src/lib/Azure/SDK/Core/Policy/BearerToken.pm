use v5.36;
use feature 'class';
no warnings 'experimental::class';

use Azure::SDK::Core::AuthenticationError;
use Azure::SDK::Core::Policy;
use Azure::SDK::Core::TokenRequestContext;

class Azure::SDK::Core::Policy::BearerToken :isa(Azure::SDK::Core::Policy) {
    use Carp qw(croak);
    use JSON::PP ();
    use MIME::Base64 qw(decode_base64);
    use Scalar::Util qw(blessed);
    use URI ();

    my %ALLOWED_AUTHORITY_HOSTS = map { $_ => 1 } (
        'login.microsoftonline.com',
        'login.microsoftonline.us',
        'login.partner.microsoftonline.cn',
        'login.chinacloudapi.cn',
    );

    field $credential         :param :reader = undef;
    field $scopes             :param = undef;
    field $tenant_id          :param :reader = undef;
    field $allow_multi_tenant :param :reader = 0;
    field $enable_cae         :param :reader = 1;

    ADJUST {
        croak 'Azure::SDK::Core::Policy::BearerToken requires a TokenCredential'
            unless blessed($credential) && $credential->isa('Azure::SDK::Core::TokenCredential');
        croak 'Azure::SDK::Core::Policy::BearerToken requires a non-empty scopes arrayref'
            unless ref $scopes eq 'ARRAY' && $scopes->@* > 0;

        # Validate scopes and tenant_id eagerly via TokenRequestContext.
        my $probe = Azure::SDK::Core::TokenRequestContext->new(
            scopes     => $scopes,
            tenant_id  => $tenant_id,
            enable_cae => $enable_cae,
        );
        $scopes = $probe->scopes;
        $allow_multi_tenant = $allow_multi_tenant ? 1 : 0;
        $enable_cae         = $enable_cae ? 1 : 0;
    }

    method scopes () {
        return [ $scopes->@* ];
    }

    method send ($context, $request, $next) {
        _assert_safe_target($request->url);

        my $token_ctx = Azure::SDK::Core::TokenRequestContext->new(
            scopes     => $scopes,
            tenant_id  => $tenant_id,
            enable_cae => $enable_cae,
        );
        my $access_token = $self->_acquire_bearer_token($token_ctx);
        $request->set_header('Authorization', 'Bearer ' . $access_token->token->reveal);

        my $response = $next->($context, $request);
        return $response unless ($response->status // 0) == 401;

        my $challenge = _parse_bearer_challenge($response->header('www-authenticate'));
        return $response unless defined $challenge;

        my ($claims_json, $challenge_tenant);
        my $should_retry = 0;

        if ($enable_cae
            && lc($challenge->{error} // '') eq 'insufficient_claims'
            && defined $challenge->{claims}
            && length $challenge->{claims})
        {
            $claims_json = _decode_claims($challenge->{claims});
            $should_retry = 1;
        }

        if ($allow_multi_tenant
            && defined $challenge->{authorization_uri}
            && length $challenge->{authorization_uri})
        {
            my $extracted = _extract_authority_tenant($challenge->{authorization_uri});
            if (defined $extracted && (!defined $tenant_id || lc($extracted) ne lc($tenant_id))) {
                $challenge_tenant = $extracted;
                $should_retry = 1;
            }
        }

        return $response unless $should_retry;

        my $retry_ctx = Azure::SDK::Core::TokenRequestContext->new(
            scopes     => $scopes,
            claims     => $claims_json,
            tenant_id  => $challenge_tenant // $tenant_id,
            enable_cae => $enable_cae,
        );
        my $refreshed = $self->_acquire_bearer_token($retry_ctx);
        $request->set_header('Authorization', 'Bearer ' . $refreshed->token->reveal);

        # Bounded single retry per invocation: return the second response as-is
        # even if it is another 401 so challenge loops cannot happen.
        return $next->($context, $request);
    }

    method _acquire_bearer_token ($token_ctx) {
        my $token = $credential->get_token($token_ctx);
        if (!blessed($token) || !$token->isa('Azure::SDK::Core::AccessToken')) {
            Azure::SDK::Core::AuthenticationError->new(
                message => 'TokenCredential->get_token did not return an Azure::SDK::Core::AccessToken',
                code    => 'InvalidAccessToken',
            )->throw;
        }
        if (lc($token->token_type) ne 'bearer') {
            Azure::SDK::Core::AuthenticationError->new(
                message => 'BearerToken policy supports Bearer tokens only; received ' . $token->token_type,
                code    => 'UnsupportedTokenType',
            )->throw;
        }
        return $token;
    }

    sub _assert_safe_target ($url) {
        my $uri = URI->new($url // '');
        my $scheme = $uri->scheme;
        my $host   = eval { $uri->host };
        if (!defined $scheme || $scheme !~ /\Ahttps?\z/ || !defined $host || !length $host) {
            Azure::SDK::Core::AuthenticationError->new(
                message => 'BearerToken target must be an absolute http or https URL with a host',
                code    => 'InvalidTargetUrl',
            )->throw;
        }
        if (defined $uri->userinfo || defined $uri->fragment) {
            Azure::SDK::Core::AuthenticationError->new(
                message => 'BearerToken target must not include userinfo or a fragment',
                code    => 'InvalidTargetUrl',
            )->throw;
        }
        if ($scheme eq 'http' && $host !~ /\A(?:localhost|127\.0\.0\.1|\[?::1\]?)\z/i) {
            Azure::SDK::Core::AuthenticationError->new(
                message => 'BearerToken authentication requires HTTPS outside loopback',
                code    => 'HttpsRequired',
            )->throw;
        }
    }

    sub _parse_bearer_challenge ($header) {
        return undef unless defined $header;
        my @values = ref $header eq 'ARRAY' ? $header->@* : ($header);

        for my $raw (@values) {
            next unless defined $raw && length $raw;
            # Locate a Bearer challenge segment, even when combined with other
            # schemes such as "HMAC-SHA256, Bearer realm=..., error=...".
            next unless $raw =~ /(?:^|,\s*)Bearer\s+(.*)\z/i;
            my $rest = $1;

            my %params;
            while ($rest =~ /\G\s*([A-Za-z0-9_-]+)\s*=\s*(?:"((?:\\.|[^"\\])*)"|([^\s,]+))\s*(?:,\s*)?/gc) {
                my $key = lc($1);
                my $val = defined $2 ? $2 : $3;
                $val =~ s/\\(.)/$1/g if defined $2;
                $params{$key} = $val;
            }
            return \%params if %params;
        }
        return undef;
    }

    sub _decode_claims ($encoded) {
        my $b64 = $encoded;
        $b64 =~ tr/-_/+\//;
        my $rem = length($b64) % 4;
        $b64 .= '=' x (4 - $rem) if $rem == 2 || $rem == 3;
        if ($rem == 1 || $b64 !~ m{\A[A-Za-z0-9+/]+={0,2}\z}) {
            Azure::SDK::Core::AuthenticationError->new(
                message => 'WWW-Authenticate claims challenge is not valid Base64',
                code    => 'InvalidClaimsChallenge',
            )->throw;
        }
        my $decoded = decode_base64($b64);
        my $parsed = eval { JSON::PP->new->utf8->decode($decoded) };
        if ($@ || ref $parsed ne 'HASH') {
            Azure::SDK::Core::AuthenticationError->new(
                message => 'WWW-Authenticate claims challenge did not decode to a JSON object',
                code    => 'InvalidClaimsChallenge',
            )->throw;
        }
        utf8::decode($decoded);
        return $decoded;
    }

    sub _extract_authority_tenant ($auth_uri) {
        my $uri = URI->new($auth_uri);
        my $scheme = $uri->scheme // '';
        my $host   = lc(eval { $uri->host } // '');
        return undef unless $scheme eq 'https' && $ALLOWED_AUTHORITY_HOSTS{$host};
        return undef if defined $uri->userinfo;

        my $path = $uri->path // '';
        my ($tenant) = $path =~ m{\A/([A-Za-z0-9.-]+)(?:/|\z)};
        return undef unless defined $tenant && $tenant !~ /\.\./;
        return $tenant;
    }
}

1;

__END__

=encoding utf8

=head1 NAME

Azure::SDK::Core::Policy::BearerToken - per-try OAuth 2.0 Bearer policy with CAE support

=head1 DESCRIPTION

Acquires an L<Azure::SDK::Core::AccessToken> on every pipeline try via
L<Azure::SDK::Core::TokenCredential>, enforces HTTPS outside loopback before
invoking C<get_token>, verifies the token scheme is C<Bearer>, and handles
C<401> C<WWW-Authenticate: Bearer> Continuous Access Evaluation (CAE) claims
challenges (and optional multi-tenant C<authorization_uri> challenges) with a
bounded single retry.

=cut
