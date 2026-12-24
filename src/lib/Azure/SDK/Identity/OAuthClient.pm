use v5.36;
use feature 'class';
no warnings 'experimental::class';

use Azure::SDK::Core::AccessToken;
use Azure::SDK::Core::Request;
use Azure::SDK::Core::Transport::Default;
use Azure::SDK::Identity::AuthenticationFailedError;

class Azure::SDK::Identity::OAuthClient {
    use Carp qw(croak);
    use JSON::PP ();
    use Scalar::Util qw(blessed);
    use Time::HiRes ();
    use Time::Local ();
    use URI ();
    use URI::Escape qw(uri_escape_utf8);

    use constant DEFAULT_AUTHORITY_HOST => 'https://login.microsoftonline.com';
    use constant JWT_BEARER_ASSERTION_TYPE =>
        'urn:ietf:params:oauth:client-assertion-type:jwt-bearer';

    my %ALLOWED_AUTHORITIES = map { $_ => 1 } (
        'login.microsoftonline.com',
        'login.microsoftonline.us',
        'login.partner.microsoftonline.cn',
        'login.chinacloudapi.cn',
    );

    my %TRANSIENT_STATUS = map { $_ => 1 } (408, 429, 500, 502, 503, 504, 599);

    field $authority_host           :param :reader = DEFAULT_AUTHORITY_HOST;
    field $allow_loopback_authority :param :reader = 0;
    field $transport                :param = undef;
    field $clock                    :param = undef;
    field $sleeper                  :param = undef;
    field $max_retries              :param :reader = 3;
    field $base_delay               :param :reader = 0.5;

    ADJUST {
        $authority_host //= DEFAULT_AUTHORITY_HOST;
        $authority_host = _normalize_authority_host($authority_host, $allow_loopback_authority);

        $transport //= Azure::SDK::Core::Transport::Default->new;
        $clock     //= sub { time };
        $sleeper   //= sub ($seconds) { Time::HiRes::sleep($seconds) };

        croak 'OAuthClient clock must be a coderef'   unless ref $clock eq 'CODE';
        croak 'OAuthClient sleeper must be a coderef' unless ref $sleeper eq 'CODE';
        croak 'OAuthClient max_retries must be a non-negative integer'
            unless defined $max_retries && $max_retries =~ /\A\d+\z/;
    }

    method request_token (%args) {
        my $tenant_id       = _validate_tenant_id($args{tenant_id});
        my $client_id       = $args{client_id};
        my $context         = $args{context};
        my $credential_name = $args{credential_name} // 'OAuthClient';

        croak 'OAuthClient requires a non-empty client_id'
            unless defined $client_id && !ref $client_id && length $client_id && $client_id !~ /[\x00-\x1f\x7f\s]/;
        croak 'OAuthClient requires a TokenRequestContext'
            unless blessed($context) && $context->isa('Azure::SDK::Core::TokenRequestContext');

        my @secrets_to_scrub;
        my @pairs = (
            [ 'grant_type', 'client_credentials' ],
            [ 'client_id',  $client_id ],
            [ 'scope',      join(' ', $context->scopes->@*) ],
        );

        if (defined $args{client_secret}) {
            my $raw_secret = blessed($args{client_secret})
                && $args{client_secret}->isa('Azure::SDK::Core::SecretString')
                ? $args{client_secret}->reveal
                : $args{client_secret};
            push @secrets_to_scrub, $raw_secret if defined $raw_secret && length $raw_secret;
            push @pairs, [ 'client_secret', $raw_secret ];
        }
        elsif (defined $args{client_assertion}) {
            my $raw_assertion = blessed($args{client_assertion})
                && $args{client_assertion}->isa('Azure::SDK::Core::SecretString')
                ? $args{client_assertion}->reveal
                : $args{client_assertion};
            push @secrets_to_scrub, $raw_assertion if defined $raw_assertion && length $raw_assertion;
            push @pairs,
                [ 'client_assertion_type', JWT_BEARER_ASSERTION_TYPE ],
                [ 'client_assertion',      $raw_assertion ];
        }
        else {
            croak 'OAuthClient requires either client_secret or client_assertion';
        }

        if (defined $context->claims) {
            my $claims_payload = _prepare_claims_payload($context->claims, $context->enable_cae);
            push @pairs, [ 'claims', $claims_payload ];
        }

        my $body = join('&', map {
            uri_escape_utf8($_->[0]) . '=' . uri_escape_utf8($_->[1])
        } @pairs);
        my $url = "$authority_host/$tenant_id/oauth2/v2.0/token";

        my $attempt = 0;
        my $response;
        while (1) {
            my $request = Azure::SDK::Core::Request->new(
                method  => 'POST',
                url     => $url,
                headers => {
                    'Content-Type' => 'application/x-www-form-urlencoded',
                    'Accept'       => 'application/json',
                },
                body => $body,
            );

            my $res = eval { $transport->send($request) };
            my $err = $@;

            if ($err) {
                if ($attempt >= $max_retries) {
                    Azure::SDK::Identity::AuthenticationFailedError->new(
                        message         => "$credential_name token request failed due to transport error",
                        code            => 'TransportError',
                        credential_name => $credential_name,
                    )->throw;
                }
                $sleeper->($self->_retry_delay(undef, $attempt));
                $attempt++;
                next;
            }

            $response = $res;
            my $status = $response->status // 0;
            last if $status >= 200 && $status < 300;

            if ($TRANSIENT_STATUS{$status} && $attempt < $max_retries) {
                $sleeper->($self->_retry_delay($response, $attempt));
                $attempt++;
                next;
            }

            _throw_oauth_error($response, $credential_name, \@secrets_to_scrub);
        }

        return _parse_token_response($response, $clock->(), $credential_name, \@secrets_to_scrub);
    }

    sub _normalize_authority_host ($raw, $allow_loopback) {
        croak 'authority_host must be a non-empty string'
            unless defined $raw && !ref $raw && length $raw;
        croak 'authority_host contains control characters'
            if $raw =~ /[\x00-\x1f\x7f]/;

        my $candidate = $raw;
        $candidate = "https://$candidate" unless $candidate =~ m{\A[A-Za-z][A-Za-z0-9+.-]*://};
        my $uri = URI->new($candidate);

        my $scheme = lc($uri->scheme // '');
        my $host   = lc(eval { $uri->host } // '');
        croak 'authority_host must be an absolute https URL with a host'
            unless ($scheme eq 'https' || $scheme eq 'http') && length $host;
        croak 'authority_host must not contain userinfo, path, query, or fragment'
            if defined $uri->userinfo
            || defined $uri->query
            || defined $uri->fragment
            || (($uri->path // '') !~ m{\A/?\z});

        my $is_loopback = $host =~ /\A(?:localhost|127\.0\.0\.1|\[?::1\]?)\z/i;
        if ($is_loopback && $allow_loopback) {
            return "$scheme://" . $uri->authority;
        }
        croak "authority_host '$host' must use HTTPS"
            unless $scheme eq 'https';
        croak "authority_host '$host' is not an allowlisted Microsoft Entra authority"
            unless $ALLOWED_AUTHORITIES{$host};

        return "https://$host";
    }

    sub _validate_tenant_id ($tenant_id) {
        croak 'tenant_id is required and must be a valid ASCII tenant identifier'
            unless defined $tenant_id
            && !ref $tenant_id
            && $tenant_id =~ /\A[A-Za-z0-9.-]+\z/
            && $tenant_id !~ /\.\./;
        return $tenant_id;
    }

    sub _prepare_claims_payload ($claims_json, $enable_cae) {
        my $decoded = eval { JSON::PP->new->decode($claims_json) };
        if ($@ || ref $decoded ne 'HASH') {
            Azure::SDK::Identity::AuthenticationFailedError->new(
                message => 'TokenRequestContext claims must be a valid JSON object',
                code    => 'InvalidClaims',
            )->throw;
        }
        if ($enable_cae) {
            $decoded->{access_token} = {} unless ref $decoded->{access_token} eq 'HASH';
            $decoded->{access_token}{xms_cc} //= { values => ['cp1'] };
        }
        return JSON::PP->new->canonical->encode($decoded);
    }

    sub _parse_token_response ($response, $now, $credential_name, $secrets) {
        my $data = eval { JSON::PP->new->utf8->decode($response->body // '') };
        if ($@ || ref $data ne 'HASH') {
            Azure::SDK::Identity::AuthenticationFailedError->new(
                message         => "$credential_name received invalid JSON from token endpoint",
                status          => $response->status,
                code            => 'InvalidTokenResponse',
                credential_name => $credential_name,
            )->throw;
        }

        my $access_token = $data->{access_token};
        my $expires_in   = $data->{expires_in};
        my $refresh_in   = $data->{refresh_in};
        my $token_type   = $data->{token_type} // 'Bearer';

        if (!defined $access_token || ref $access_token || !length $access_token) {
            Azure::SDK::Identity::AuthenticationFailedError->new(
                message         => "$credential_name token response missing access_token",
                status          => $response->status,
                code            => 'InvalidTokenResponse',
                credential_name => $credential_name,
            )->throw;
        }
        if (!defined $expires_in || ref $expires_in || $expires_in !~ /\A\d+(?:\.\d+)?\z/) {
            Azure::SDK::Identity::AuthenticationFailedError->new(
                message         => "$credential_name token response missing numeric expires_in",
                status          => $response->status,
                code            => 'InvalidTokenResponse',
                credential_name => $credential_name,
            )->throw;
        }

        my $refresh_on;
        if (defined $refresh_in && !ref $refresh_in && $refresh_in =~ /\A\d+(?:\.\d+)?\z/) {
            $refresh_on = $now + $refresh_in;
        }

        return Azure::SDK::Core::AccessToken->new(
            token      => $access_token,
            expires_on => $now + $expires_in,
            refresh_on => $refresh_on,
            token_type => $token_type,
        );
    }

    sub _throw_oauth_error ($response, $credential_name, $secrets) {
        my $status = $response->status;
        my $parsed = eval { JSON::PP->new->utf8->decode($response->body // '') };

        my $code           = 'AuthenticationFailed';
        my $description    = "Token endpoint returned HTTP $status";
        my $correlation_id = undef;
        my $error_codes    = [];

        if (!$@ && ref $parsed eq 'HASH') {
            $code = $parsed->{error}
                if defined $parsed->{error} && !ref $parsed->{error} && length $parsed->{error};
            if (defined $parsed->{error_description} && !ref $parsed->{error_description} && length $parsed->{error_description}) {
                $description = $parsed->{error_description};
                $description =~ s/[\x00-\x1f\x7f]+/ /g;
                $description = substr($description, 0, 512) if length($description) > 512;
            }
            $correlation_id = $parsed->{correlation_id}
                if defined $parsed->{correlation_id} && !ref $parsed->{correlation_id};
            $error_codes = [ grep { defined && !ref } $parsed->{error_codes}->@* ]
                if ref $parsed->{error_codes} eq 'ARRAY';
        }

        for my $secret ($secrets->@*) {
            next unless defined $secret && length $secret;
            $description =~ s/\Q$secret\E/[REDACTED]/g;
            $code        =~ s/\Q$secret\E/[REDACTED]/g;
        }

        Azure::SDK::Identity::AuthenticationFailedError->new(
            message         => "$credential_name authentication failed ($code): $description",
            status          => $status,
            code            => $code,
            credential_name => $credential_name,
            correlation_id  => $correlation_id,
            error_codes     => $error_codes,
        )->throw;
    }

    method _retry_delay ($response, $attempt) {
        if (defined $response) {
            if (defined(my $ra = $response->header('retry-after'))) {
                $ra =~ s/\A\s+|\s+\z//g;
                if ($ra =~ /\A[0-9]+\z/) {
                    return $ra > 60 ? 60 : $ra + 0;
                }
                if (defined(my $secs = _http_date_delay($ra, $clock->()))) {
                    return $secs > 60 ? 60 : $secs;
                }
            }
        }
        my $delay = $base_delay * (2 ** $attempt);
        my $half  = $delay / 2;
        return $half + rand() * $half;
    }

    sub _http_date_delay ($value, $now) {
        my %month = (
            Jan => 0, Feb => 1, Mar => 2, Apr => 3, May => 4,  Jun => 5,
            Jul => 6, Aug => 7, Sep => 8, Oct => 9, Nov => 10, Dec => 11,
        );
        return undef unless $value =~ m{
            \A \s* \w+ ,\s*
            (\d{1,2}) \s+ (\w{3}) \s+ (\d{4}) \s+
            (\d{2}) : (\d{2}) : (\d{2}) \s* GMT \s* \z
        }x;
        my ($mday, $mon, $year, $hour, $min, $sec) = ($1, $2, $3, $4, $5, $6);
        return undef unless defined $month{$mon};
        my $target = eval { Time::Local::timegm_modern($sec, $min, $hour, $mday, $month{$mon}, $year) };
        return undef if $@ || !defined $target;
        my $delta = $target - $now;
        return $delta > 0 ? $delta : 0;
    }
}

1;

__END__

=encoding utf8

=head1 NAME

Azure::SDK::Identity::OAuthClient - shared Microsoft Entra OAuth 2.0 token client

=head1 DESCRIPTION

Implements form-encoded C<POST /<tenant>/oauth2/v2.0/token> requests with
allowlisted public/sovereign authority hosts, strict tenant/scope validation,
CAE C<xms_cc> claims capability merging, RFC 6749 error normalization with full
secret redaction, and internal transient retry (C<408, 429, 500, 502, 503, 504,
599> honoring C<Retry-After>).

=cut
