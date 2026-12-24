use v5.36;
use feature 'class';
no warnings 'experimental::class';

use FindBin qw($Bin);
use lib "$Bin/../../src/lib";

use Data::Dumper ();
use File::Temp qw(tempdir);
use JSON::PP ();
use Test::More;

use Azure::SDK::Core::Response;
use Azure::SDK::Core::TokenRequestContext;
use Azure::SDK::Identity::ClientSecretCredential;
use Azure::SDK::Identity::EnvironmentCredential;
use Azure::SDK::Identity::OAuthClient;
use Azure::SDK::Identity::TokenCache;
use Azure::SDK::Identity::WorkloadIdentityCredential;

class RecordingOAuthTransport {
    field $responses :param;
    field @requests;

    method send ($request) {
        push @requests, {
            method       => $request->method,
            url          => $request->url,
            content_type => $request->header('content-type'),
            body         => $request->body,
        };
        my $next = shift $responses->@*;
        die $next if defined $next && !ref $next;
        return $next // Azure::SDK::Core::Response->new(status => 500, body => '{}');
    }

    method requests () { return [ @requests ]; }
    method count    () { return scalar @requests; }
}

sub load_fixture ($name) {
    my $path = "$Bin/../fixtures/identity/$name";
    open my $fh, '<:raw', $path or die "open $path: $!";
    local $/;
    my $raw = <$fh>;
    close $fh;
    return JSON::PP->new->utf8->decode($raw);
}

sub json_response ($fixture_part) {
    return Azure::SDK::Core::Response->new(
        status  => $fixture_part->{status},
        headers => $fixture_part->{headers} // {},
        body    => JSON::PP->new->utf8->encode($fixture_part->{body}),
    );
}

subtest 'ClientSecretCredential acquires, caches, honors refresh_in, and invalidates on fork()' => sub {
    my $ok_fixture = load_fixture('entra-token-success.json');
    my $now = 1_000_000;
    my $pid = 1001;

    my $transport = RecordingOAuthTransport->new(
        responses => [
            json_response($ok_fixture->{response}),
            Azure::SDK::Core::Response->new(
                status => 200,
                body   => JSON::PP->new->utf8->encode({
                    access_token => 'refreshed-token-2',
                    expires_in   => 3600,
                    token_type   => 'Bearer',
                }),
            ),
            Azure::SDK::Core::Response->new(
                status => 200,
                body   => JSON::PP->new->utf8->encode({
                    access_token => 'post-fork-token-3',
                    expires_in   => 3600,
                    token_type   => 'Bearer',
                }),
            ),
        ],
    );

    my $cache = Azure::SDK::Identity::TokenCache->new(
        clock        => sub { $now },
        pid_provider => sub { $pid },
    );

    my $secret_value = 'super-secret-client-password-999';
    my $cred = Azure::SDK::Identity::ClientSecretCredential->new(
        tenant_id     => '00000000-0000-0000-0000-000000000000',
        client_id     => '00000000-0000-0000-0000-000000000001',
        client_secret => $secret_value,
        transport     => $transport,
        clock         => sub { $now },
        sleeper       => sub { },
        cache         => $cache,
    );

    my $ctx = Azure::SDK::Core::TokenRequestContext->new(
        scopes => ['https://storage.azure.com/.default'],
    );

    my $t1 = $cred->get_token($ctx);
    is($t1->token->reveal, 'synthetic-entra-access-token-fixture', 'first token acquired');
    is($t1->expires_on, $now + 3599, 'expires_on computed from expires_in');
    is($t1->refresh_on, $now + 1799, 'refresh_on computed from refresh_in');
    is($transport->count, 1, 'one HTTP token call made');
    is(
        $transport->requests->[0]{url},
        'https://login.microsoftonline.com/00000000-0000-0000-0000-000000000000/oauth2/v2.0/token',
        'default public Entra v2 token endpoint used',
    );

    # Cache hit before refresh_on.
    $now += 1000;
    my $t1_cached = $cred->get_token($ctx);
    is($t1_cached->token->reveal, 'synthetic-entra-access-token-fixture', 'cached token reused before refresh_on');
    is($transport->count, 1, 'no extra HTTP call on cache hit');

    # Proactive refresh at refresh_on (1799s).
    $now = 1_000_000 + 1799;
    my $t2 = $cred->get_token($ctx);
    is($t2->token->reveal, 'refreshed-token-2', 'proactive refresh triggered at refresh_on');
    is($transport->count, 2, 'second HTTP call made after refresh_on');

    # Fork invalidation (PID changes).
    $pid = 2002;
    my $t3 = $cred->get_token($ctx);
    is($t3->token->reveal, 'post-fork-token-3', 'forked child discards inherited parent cache');
    is($transport->count, 3, 'third HTTP call made after PID change');

    # Data::Dumper never leaks client_secret or access_token.
    my $dumped = do {
        local $SIG{__WARN__} = sub { };
        Data::Dumper::Dumper($cred, $t3);
    };
    unlike($dumped, qr/\Q$secret_value\E/, 'Data::Dumper never leaks client_secret');
    unlike($dumped, qr/post-fork-token-3/, 'Data::Dumper never leaks access_token');
};

subtest 'OAuthClient handles RFC 6749 transient retries vs terminal errors with full redaction' => sub {
    my $throttled = load_fixture('entra-error-throttled.json');
    my $ok        = load_fixture('entra-token-success.json');
    my $invalid   = load_fixture('entra-error-invalid-client.json');

    my @sleeps;
    my $transport = RecordingOAuthTransport->new(
        responses => [
            json_response($throttled->{response}),
            json_response($ok->{response}),
        ],
    );
    my $oauth = Azure::SDK::Identity::OAuthClient->new(
        transport => $transport,
        clock     => sub { 1000 },
        sleeper   => sub ($s) { push @sleeps, $s },
    );

    my $tok = $oauth->request_token(
        tenant_id     => 'tenant-1',
        client_id     => 'client-1',
        client_secret => 'my-very-secret-value',
        context       => Azure::SDK::Core::TokenRequestContext->new(scopes => ['https://storage.azure.com/.default']),
    );
    is($tok->token->reveal, 'synthetic-entra-access-token-fixture', '429 throttled request retried and succeeded');
    is_deeply(\@sleeps, [2], 'Retry-After header (2s) honored');
    is($transport->count, 2, 'two attempts performed');

    # Terminal 401 invalid_client must NOT retry and must redact any echoed secret.
    my $secret = 'top-secret-password-xyz';
    my $bad_body = {
        $invalid->{response}{body}->%*,
        error_description => "AADSTS7000215: echoed $secret in server error",
    };
    my $t_bad = RecordingOAuthTransport->new(
        responses => [
            Azure::SDK::Core::Response->new(
                status  => 401,
                headers => $invalid->{response}{headers},
                body    => JSON::PP->new->utf8->encode($bad_body),
            ),
        ],
    );
    my $oauth_bad = Azure::SDK::Identity::OAuthClient->new(
        transport => $t_bad,
        clock     => sub { 1000 },
        sleeper   => sub { },
    );

    eval {
        $oauth_bad->request_token(
            tenant_id     => 'tenant-1',
            client_id     => 'client-1',
            client_secret => $secret,
            context       => Azure::SDK::Core::TokenRequestContext->new(scopes => ['https://storage.azure.com/.default']),
        );
    };
    my $err = $@;

    isa_ok($err, 'Azure::SDK::Identity::AuthenticationFailedError');
    isa_ok($err, 'Azure::SDK::Core::AuthenticationError');
    ok(!$err->isa('Azure::SDK::Core::Error'), 'auth error is separate from Core::Error');
    ok(!$err->can('body'), 'no raw body accessor');
    is($t_bad->count, 1, 'terminal 401 invalid_client is not retried');
    is($err->code, 'invalid_client', 'RFC 6749 error code preserved');
    is($err->correlation_id, '11111111-1111-1111-1111-111111111111', 'correlation_id preserved');
    is_deeply($err->error_codes, [7000215], 'AADSTS error_codes preserved');
    unlike($err->message, qr/\Q$secret\E/, 'secret scrubbed from error message');
    unlike($err->to_string, qr/\Q$secret\E/, 'secret scrubbed from to_string');
};

subtest 'OAuthClient enforces sovereign authority allowlist and merges CAE xms_cc claims' => sub {
    for my $host (
        'https://login.microsoftonline.com',
        'https://login.microsoftonline.us',
        'https://login.partner.microsoftonline.cn',
        'https://login.chinacloudapi.cn',
    ) {
        my $c = Azure::SDK::Identity::OAuthClient->new(authority_host => $host);
        is($c->authority_host, $host, "allowlisted authority $host accepted");
    }

    eval { Azure::SDK::Identity::OAuthClient->new(authority_host => 'https://evil.example.com') };
    like($@, qr/not an allowlisted Microsoft Entra authority/, 'arbitrary authority host rejected');

    eval { Azure::SDK::Identity::OAuthClient->new(authority_host => 'http://login.microsoftonline.com') };
    like($@, qr/must use HTTPS/, 'plaintext HTTP authority rejected');

    # CAE claims merge sends xms_cc cp1 alongside challenge claims.
    my $ok = load_fixture('entra-token-success.json');
    my $transport = RecordingOAuthTransport->new(responses => [ json_response($ok->{response}) ]);
    my $oauth = Azure::SDK::Identity::OAuthClient->new(transport => $transport, clock => sub { 100 });

    $oauth->request_token(
        tenant_id     => 'tenant-1',
        client_id     => 'client-1',
        client_secret => 'sec',
        context       => Azure::SDK::Core::TokenRequestContext->new(
            scopes => ['https://storage.azure.com/.default'],
            claims => '{"access_token":{"acrs":{"essential":true,"value":"cp1"}}}',
        ),
    );
    like($transport->requests->[0]{body}, qr/claims=/, 'claims form parameter sent');
    like($transport->requests->[0]{body}, qr/xms_cc/, 'CAE xms_cc capability merged into claims');
};

subtest 'WorkloadIdentityCredential reads projected token file, rotates after TTL, and enforces 64 KiB cap' => sub {
    my $dir = tempdir(CLEANUP => 1);
    my $file = "$dir/federated-token";
    my $write_token = sub ($content) {
        open my $fh, '>:raw', $file or die "write $file: $!";
        print {$fh} $content;
        close $fh;
    };

    $write_token->("eyJhbGciOiJSUzI1NiJ9.initial-oidc-assertion.sig\n");

    my $now = 5000;
    my $transport = RecordingOAuthTransport->new(
        responses => [
            Azure::SDK::Core::Response->new(
                status => 200,
                body   => JSON::PP->new->utf8->encode({ access_token => 'wi-tok-1', expires_in => 600 }),
            ),
            Azure::SDK::Core::Response->new(
                status => 200,
                body   => JSON::PP->new->utf8->encode({ access_token => 'wi-tok-2', expires_in => 600 }),
            ),
        ],
    );

    my $cred = Azure::SDK::Identity::WorkloadIdentityCredential->new(
        env => {
            AZURE_TENANT_ID            => 'tenant-wi',
            AZURE_CLIENT_ID            => 'client-wi',
            AZURE_FEDERATED_TOKEN_FILE => $file,
        },
        transport => $transport,
        clock     => sub { $now },
        sleeper   => sub { },
    );

    my $ctx = Azure::SDK::Core::TokenRequestContext->new(scopes => ['https://storage.azure.com/.default']);
    my $t1 = $cred->get_token($ctx);
    is($t1->token->reveal, 'wi-tok-1', 'workload identity token acquired');
    like($transport->requests->[0]{body}, qr/client_assertion=eyJhbGciOiJSUzI1NiJ9\.initial-oidc-assertion\.sig/, 'jwt-bearer assertion sent');

    # Rotate token file and advance past 5-minute TTL + expiry skew.
    $write_token->("eyJhbGciOiJSUzI1NiJ9.rotated-oidc-assertion.sig\n");
    $now += 305;
    my $t2 = $cred->get_token($ctx);
    is($t2->token->reveal, 'wi-tok-2', 'token re-acquired with rotated assertion');
    like($transport->requests->[1]{body}, qr/client_assertion=eyJhbGciOiJSUzI1NiJ9\.rotated-oidc-assertion\.sig/, 'rotated assertion re-read from file');

    # Oversized token file rejected cleanly without echoing contents.
    $write_token->('A' x (64 * 1024 + 5));
    $now += 400;
    eval { $cred->get_token($ctx) };
    my $err = $@;
    isa_ok($err, 'Azure::SDK::Identity::AuthenticationFailedError');
    is($err->code, 'TokenFileTooLarge', 'oversized federated token file rejected');
    unlike($err->message, qr/AAAA/, 'file contents never echoed');

    # Unconfigured workload identity throws CredentialUnavailableError.
    my $unconf = Azure::SDK::Identity::WorkloadIdentityCredential->new(env => {});
    eval { $unconf->get_token($ctx) };
    isa_ok($@, 'Azure::SDK::Identity::CredentialUnavailableError', 'absent env throws CredentialUnavailableError');
};

subtest 'EnvironmentCredential delegates ClientSecret, fails fast on cert env, and ignores workload env' => sub {
    my $ctx = Azure::SDK::Core::TokenRequestContext->new(scopes => ['https://storage.azure.com/.default']);

    # Gate 2.4 fail-fast on AZURE_CLIENT_CERTIFICATE_PATH.
    my $cert_env = Azure::SDK::Identity::EnvironmentCredential->new(
        env => {
            AZURE_TENANT_ID               => 't1',
            AZURE_CLIENT_ID               => 'c1',
            AZURE_CLIENT_CERTIFICATE_PATH => '/path/to/cert.pem',
        },
    );
    eval { $cert_env->get_token($ctx) };
    my $cert_err = $@;
    isa_ok($cert_err, 'Azure::SDK::Identity::AuthenticationFailedError', 'cert env fails fast with terminal AuthenticationFailedError');
    ok(!$cert_err->isa('Azure::SDK::Identity::CredentialUnavailableError'), 'cert env never silently continues chain');
    is($cert_err->code, 'UnsupportedCertificateCredential', 'explicit unsupported cert error code');
    like($cert_err->message, qr/X\.509\/PKCS#12/, 'error notes lack of Perl stdlib X.509/PKCS#12');
    like($cert_err->message, qr/smallest dependency/, 'error notes ongoing smallest-dependency evaluation');

    # Workload env vars alone -> CredentialUnavailableError (left to WorkloadIdentityCredential).
    my $wi_only = Azure::SDK::Identity::EnvironmentCredential->new(
        env => {
            AZURE_TENANT_ID            => 't1',
            AZURE_CLIENT_ID            => 'c1',
            AZURE_FEDERATED_TOKEN_FILE => '/var/run/secrets/token',
        },
    );
    eval { $wi_only->get_token($ctx) };
    isa_ok($@, 'Azure::SDK::Identity::CredentialUnavailableError', 'workload-only env continues chain to WorkloadIdentityCredential');

    # Partial SP config fails fast.
    my $partial = Azure::SDK::Identity::EnvironmentCredential->new(
        env => { AZURE_CLIENT_SECRET => 'only-secret' },
    );
    eval { $partial->get_token($ctx) };
    isa_ok($@, 'Azure::SDK::Identity::AuthenticationFailedError', 'partial service-principal env fails fast');

    # Complete SP config acquires token through ClientSecretCredential.
    my $ok = load_fixture('entra-token-success.json');
    my $transport = RecordingOAuthTransport->new(responses => [ json_response($ok->{response}) ]);
    my $env_cred = Azure::SDK::Identity::EnvironmentCredential->new(
        env => {
            AZURE_TENANT_ID      => '00000000-0000-0000-0000-000000000000',
            AZURE_CLIENT_ID      => '00000000-0000-0000-0000-000000000001',
            AZURE_CLIENT_SECRET  => 'env-secret',
            AZURE_AUTHORITY_HOST => 'https://login.microsoftonline.us',
        },
        transport => $transport,
        clock     => sub { 100 },
        sleeper   => sub { },
    );
    my $tok = $env_cred->get_token($ctx);
    is($tok->token->reveal, 'synthetic-entra-access-token-fixture', 'EnvironmentCredential acquires token via ClientSecretCredential');
    like($transport->requests->[0]{url}, qr{\Ahttps://login\.microsoftonline\.us/}, 'AZURE_AUTHORITY_HOST honored');
};

done_testing();
