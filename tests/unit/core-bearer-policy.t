use v5.36;
use feature 'class';
no warnings 'experimental::class';

use FindBin qw($Bin);
use lib "$Bin/../../src/lib";

use JSON::PP ();
use MIME::Base64 qw(encode_base64);
use Test::More;

use Azure::SDK::Core::AccessToken;
use Azure::SDK::Core::AuthenticationError;
use Azure::SDK::Core::Context;
use Azure::SDK::Core::Pipeline;
use Azure::SDK::Core::Policy::BearerToken;
use Azure::SDK::Core::Policy::Retry;
use Azure::SDK::Core::Request;
use Azure::SDK::Core::Response;
use Azure::SDK::Core::TokenCredential;
use Azure::SDK::Core::TokenRequestContext;

class StubTokenCredential :isa(Azure::SDK::Core::TokenCredential) {
    field $handler :param;
    field @contexts;

    method get_token ($context) {
        push @contexts, $context;
        return $handler->($context, scalar @contexts);
    }

    method contexts () { return [ @contexts ]; }
    method calls    () { return scalar @contexts; }
}

class ScriptedServiceTransport {
    field $responses :param;
    field @seen;

    method send ($request) {
        push @seen, {
            url           => $request->url,
            authorization => $request->header('authorization'),
        };
        return shift $responses->@* // Azure::SDK::Core::Response->new(status => 200);
    }

    method seen  () { return [ @seen ]; }
    method count () { return scalar @seen; }
}

sub load_fixture ($name) {
    my $path = "$Bin/../fixtures/identity/$name";
    open my $fh, '<:raw', $path or die "open $path: $!";
    local $/;
    my $raw = <$fh>;
    close $fh;
    return JSON::PP->new->utf8->decode($raw);
}

subtest 'AccessToken wraps secrets, validates epoch, and honors refresh_on before skew' => sub {
    my $tok = Azure::SDK::Core::AccessToken->new(
        token      => 'raw-secret-jwt-value',
        expires_on => 2000,
        refresh_on => 1500,
    );

    isa_ok($tok->token, 'Azure::SDK::Core::SecretString');
    is("$tok->{token}", '', 'cannot accidentally index raw field') if 0;
    is($tok->token . '', '[REDACTED]', 'SecretString redacts on stringification');
    is($tok->token->reveal, 'raw-secret-jwt-value', 'reveal returns raw token');
    is($tok->token_type, 'Bearer', 'default token_type is Bearer');

    ok(!$tok->is_stale(1499, 300), 'fresh before refresh_on');
    ok($tok->is_stale(1500, 300),  'stale at refresh_on even before expires_on - skew');

    my $no_refresh = Azure::SDK::Core::AccessToken->new(
        token      => 'tok2',
        expires_on => 2000,
    );
    ok(!$no_refresh->is_stale(1699, 300), 'fresh before 5-min fallback skew');
    ok($no_refresh->is_stale(1700, 300),  'stale at expires_on - 300s');
};

subtest 'TokenRequestContext validates scopes/tenant and normalizes cache_key' => sub {
    my $ctx1 = Azure::SDK::Core::TokenRequestContext->new(
        scopes    => [ 'https://storage.azure.com/.default', 'https://appconfig.azure.com/.default', 'https://storage.azure.com/.default' ],
        tenant_id => 'tenant-1',
    );
    my $ctx2 = Azure::SDK::Core::TokenRequestContext->new(
        scopes    => [ 'https://appconfig.azure.com/.default', 'https://storage.azure.com/.default' ],
        tenant_id => 'tenant-1',
    );
    is($ctx1->cache_key, $ctx2->cache_key, 'deduplicated/sorted scopes produce identical cache_key');

    eval { Azure::SDK::Core::TokenRequestContext->new(scopes => ['https://bad scope']) };
    like($@, qr/valid ASCII scope/, 'whitespace in scope rejected');

    eval { Azure::SDK::Core::TokenRequestContext->new(scopes => ['https://storage.azure.com/.default'], tenant_id => '../evil') };
    like($@, qr/valid ASCII tenant/, 'path traversal tenant rejected');
};

subtest 'BearerToken refuses remote HTTP before calling get_token' => sub {
    my $cred = StubTokenCredential->new(
        handler => sub ($ctx, $n) {
            return Azure::SDK::Core::AccessToken->new(token => 'should-never-issue', expires_on => 9999);
        },
    );
    my $policy = Azure::SDK::Core::Policy::BearerToken->new(
        credential => $cred,
        scopes     => ['https://storage.azure.com/.default'],
    );
    my $transport = ScriptedServiceTransport->new(responses => []);
    my $pipeline = Azure::SDK::Core::Pipeline->new(
        policies  => [ Azure::SDK::Core::Policy::Retry->new(max_retries => 3, sleeper => sub { }), $policy ],
        transport => $transport,
    );

    eval {
        $pipeline->send(
            Azure::SDK::Core::Context->new,
            Azure::SDK::Core::Request->new(method => 'GET', url => 'http://acct.blob.core.windows.net/c'),
        );
    };
    my $err = $@;

    isa_ok($err, 'Azure::SDK::Core::AuthenticationError');
    is($err->code, 'HttpsRequired', 'remote HTTP throws HttpsRequired');
    is($cred->calls, 0, 'get_token was never called for remote HTTP');
    is($transport->count, 0, 'transport was never called');
};

subtest 'BearerToken rejects non-Bearer token_type in v1' => sub {
    my $cred = StubTokenCredential->new(
        handler => sub ($ctx, $n) {
            return Azure::SDK::Core::AccessToken->new(
                token      => 'pop-token',
                expires_on => 9999,
                token_type => 'PoP',
            );
        },
    );
    my $policy = Azure::SDK::Core::Policy::BearerToken->new(
        credential => $cred,
        scopes     => ['https://storage.azure.com/.default'],
    );
    my $transport = ScriptedServiceTransport->new(responses => []);
    my $pipeline = Azure::SDK::Core::Pipeline->new(
        policies  => [ Azure::SDK::Core::Policy::Retry->new(max_retries => 2, sleeper => sub { }), $policy ],
        transport => $transport,
    );

    eval {
        $pipeline->send(
            Azure::SDK::Core::Context->new,
            Azure::SDK::Core::Request->new(method => 'GET', url => 'https://acct.blob.core.windows.net/c'),
        );
    };
    my $err = $@;

    isa_ok($err, 'Azure::SDK::Core::AuthenticationError');
    is($err->code, 'UnsupportedTokenType', 'non-Bearer scheme rejected');
    is($cred->calls, 1, 'Retry did not re-invoke terminal UnsupportedTokenType');
};

subtest 'BearerToken handles 401 CAE claims challenge with bounded single retry' => sub {
    my $fixture = load_fixture('cae-claims-challenge-401.json');

    my $cred = StubTokenCredential->new(
        handler => sub ($ctx, $n) {
            return Azure::SDK::Core::AccessToken->new(
                token      => $n == 1 ? 'initial-token' : 'stepped-up-token',
                expires_on => 9999,
            );
        },
    );
    my $policy = Azure::SDK::Core::Policy::BearerToken->new(
        credential => $cred,
        scopes     => ['https://storage.azure.com/.default'],
    );
    my $transport = ScriptedServiceTransport->new(
        responses => [
            Azure::SDK::Core::Response->new(
                status  => $fixture->{response}{status},
                headers => $fixture->{response}{headers},
            ),
            Azure::SDK::Core::Response->new(status => 200, body => 'ok'),
        ],
    );
    my $pipeline = Azure::SDK::Core::Pipeline->new(
        policies  => [$policy],
        transport => $transport,
    );

    my $res = $pipeline->send(
        Azure::SDK::Core::Context->new,
        Azure::SDK::Core::Request->new(method => 'GET', url => 'https://acct.blob.core.windows.net/?comp=list'),
    );

    is($res->status, 200, 'request succeeds after CAE claims step-up');
    is($cred->calls, 2, 'credential invoked twice (initial + CAE step-up)');
    is($cred->contexts->[0]->claims, undef, 'initial call had no claims');
    my $decoded = JSON::PP->new->decode($cred->contexts->[1]->claims);
    is_deeply($decoded, $fixture->{decoded_claims}, 'second call received decoded CAE claims JSON');
    is($transport->seen->[0]{authorization}, 'Bearer initial-token', 'first request used initial token');
    is($transport->seen->[1]{authorization}, 'Bearer stepped-up-token', 'retry used stepped-up token');
};

subtest 'BearerToken loop guard caps 401 CAE retries at one and skips plain invalid_token' => sub {
    my $fixture = load_fixture('cae-claims-challenge-401.json');

    my $cred = StubTokenCredential->new(
        handler => sub ($ctx, $n) {
            return Azure::SDK::Core::AccessToken->new(token => "tok-$n", expires_on => 9999);
        },
    );
    my $policy = Azure::SDK::Core::Policy::BearerToken->new(
        credential => $cred,
        scopes     => ['https://storage.azure.com/.default'],
    );
    my $transport = ScriptedServiceTransport->new(
        responses => [
            Azure::SDK::Core::Response->new(status => 401, headers => $fixture->{response}{headers}),
            Azure::SDK::Core::Response->new(status => 401, headers => $fixture->{response}{headers}),
            Azure::SDK::Core::Response->new(status => 200),
        ],
    );
    my $pipeline = Azure::SDK::Core::Pipeline->new(policies => [$policy], transport => $transport);

    my $res = $pipeline->send(
        Azure::SDK::Core::Context->new,
        Azure::SDK::Core::Request->new(method => 'GET', url => 'https://acct.blob.core.windows.net/c'),
    );
    is($res->status, 401, 'second 401 returned directly without looping');
    is($transport->count, 2, 'at most one CAE retry sent');
    is($cred->calls, 2, 'credential called at most twice');

    # Plain invalid_token (with combined HMAC-SHA256, Bearer header) must NOT retry.
    my $cred2 = StubTokenCredential->new(
        handler => sub ($ctx, $n) {
            return Azure::SDK::Core::AccessToken->new(token => "tok-$n", expires_on => 9999);
        },
    );
    my $transport2 = ScriptedServiceTransport->new(
        responses => [
            Azure::SDK::Core::Response->new(
                status  => 401,
                headers => { 'www-authenticate' => 'HMAC-SHA256, Bearer error="invalid_token", error_description="expired"' },
            ),
        ],
    );
    my $p2 = Azure::SDK::Core::Pipeline->new(
        policies  => [ Azure::SDK::Core::Policy::BearerToken->new(credential => $cred2, scopes => ['https://appconfig.azure.com/.default']) ],
        transport => $transport2,
    );
    my $res2 = $p2->send(
        Azure::SDK::Core::Context->new,
        Azure::SDK::Core::Request->new(method => 'GET', url => 'https://sample.azconfig.io/kv'),
    );
    is($res2->status, 401, 'plain invalid_token returns 401 without CAE retry');
    is($transport2->count, 1, 'no retry on invalid_token');
};

subtest 'BearerToken supports combined header CAE + multi-tenant authorization_uri when enabled' => sub {
    my $claims_b64 = encode_base64('{"access_token":{"acrs":{"essential":true}}}', '');
    $claims_b64 =~ tr/+\//-_/; # URL-safe base64 without padding
    $claims_b64 =~ s/=+\z//;

    my $cred = StubTokenCredential->new(
        handler => sub ($ctx, $n) {
            return Azure::SDK::Core::AccessToken->new(token => "mt-$n", expires_on => 9999);
        },
    );
    my $transport = ScriptedServiceTransport->new(
        responses => [
            Azure::SDK::Core::Response->new(
                status  => 401,
                headers => {
                    'www-authenticate' =>
                        'HMAC-SHA256, Bearer authorization_uri="https://login.microsoftonline.us/tenant-gov-42/oauth2/authorize", error="insufficient_claims", claims="' . $claims_b64 . '"',
                },
            ),
            Azure::SDK::Core::Response->new(status => 200),
        ],
    );
    my $pipeline = Azure::SDK::Core::Pipeline->new(
        policies => [
            Azure::SDK::Core::Policy::BearerToken->new(
                credential         => $cred,
                scopes             => ['https://appconfig.azure.us/.default'],
                tenant_id          => 'tenant-initial',
                allow_multi_tenant => 1,
            ),
        ],
        transport => $transport,
    );

    my $res = $pipeline->send(
        Azure::SDK::Core::Context->new,
        Azure::SDK::Core::Request->new(method => 'GET', url => 'https://sample.azconfig.us/kv'),
    );
    is($res->status, 200, 'combined header + base64url + multi-tenant retry succeeds');
    is($cred->contexts->[1]->tenant_id, 'tenant-gov-42', 'extracted tenant from allowlisted sovereign authorization_uri');
};

done_testing();
