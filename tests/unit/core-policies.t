use v5.36;
use feature 'class';
no warnings 'experimental::class';

use FindBin qw($Bin);
use lib "$Bin/../../src/lib";

use Test::More;

use Azure::SDK::Core::Request;
use Azure::SDK::Core::Response;
use Azure::SDK::Core::Context;
use Azure::SDK::Core::Policy::Headers;
use Azure::SDK::Core::Policy::Telemetry;
use Azure::SDK::Core::Policy::Diagnostics;

class DateRecordingTransport {
    field $dates_ref    :param;
    field $attempts_ref :param;
    field $statuses     :param = [503, 200];

    method send ($request) {
        $$attempts_ref++;
        push $dates_ref->@*, $request->header('x-ms-date');
        my $status = shift $statuses->@* // 200;
        return Azure::SDK::Core::Response->new(status => $status, body => '{}');
    }
}

sub make_request (%args) {
    my $url = delete $args{url} // 'https://example.test/resource';
    return Azure::SDK::Core::Request->new(
        method => 'GET',
        url    => $url,
        %args,
    );
}

# Runs a single policy in isolation with a terminal $next that records the
# request as the transport would see it.
sub run_policy ($policy, $request, $context = undef) {
    $context //= Azure::SDK::Core::Context->new;
    my $reached;
    my $next = sub ($ctx, $req) {
        $reached = $req;
        return Azure::SDK::Core::Response->new(status => 200);
    };
    my $response = $policy->send($context, $request, $next);
    return ($response, $reached);
}

subtest 'telemetry sets a User-Agent when none is present' => sub {
    my (undef, $seen) = run_policy(
        Azure::SDK::Core::Policy::Telemetry->new(user_agent => 'azure-sdk-perl/test'),
        make_request(),
    );
    is($seen->header('user-agent'), 'azure-sdk-perl/test', 'user-agent applied');
};

subtest 'telemetry does not override a caller-supplied User-Agent' => sub {
    my (undef, $seen) = run_policy(
        Azure::SDK::Core::Policy::Telemetry->new(user_agent => 'azure-sdk-perl/test'),
        make_request(headers => { 'User-Agent' => 'caller/9.9' }),
    );
    is($seen->header('user-agent'), 'caller/9.9', 'caller user-agent preserved');
};

subtest 'default headers are applied but never override existing values' => sub {
    my (undef, $seen) = run_policy(
        Azure::SDK::Core::Policy::Headers->new(headers => {
            'x-ms-version' => '2025-01-05',
            'x-ms-keep'    => 'default',
        }),
        make_request(headers => { 'x-ms-keep' => 'caller' }),
    );
    is($seen->header('x-ms-version'), '2025-01-05', 'missing default header applied');
    is($seen->header('x-ms-keep'),    'caller',     'existing header not overridden by default');
};

subtest 'per-call context headers override defaults' => sub {
    my $context = Azure::SDK::Core::Context->new(
        options => { headers => { 'x-ms-version' => '2099-01-01' } },
    );
    my (undef, $seen) = run_policy(
        Azure::SDK::Core::Policy::Headers->new(headers => { 'x-ms-version' => '2025-01-05' }),
        make_request(),
        $context,
    );
    is($seen->header('x-ms-version'), '2099-01-01', 'per-call header wins over default');
};

subtest 'diagnostics reuses an existing client request id' => sub {
    my (undef, $seen) = run_policy(
        Azure::SDK::Core::Policy::Diagnostics->new(enabled => 0),
        make_request(headers => { 'x-ms-client-request-id' => 'caller-supplied-id' }),
    );
    is($seen->header('x-ms-client-request-id'), 'caller-supplied-id', 'existing request id preserved');
};

subtest 'diagnostics generates a uuid-shaped request id when absent' => sub {
    my $context = Azure::SDK::Core::Context->new;
    my (undef, $seen) = run_policy(
        Azure::SDK::Core::Policy::Diagnostics->new(enabled => 0),
        make_request(),
        $context,
    );
    like($seen->header('x-ms-client-request-id'), qr/\A[0-9a-f-]{36}\z/, 'request id generated');
    is($context->request_id, $seen->header('x-ms-client-request-id'), 'context and header share the id');
};

subtest 'diagnostics log lines redact the url query and never echo secrets' => sub {
    my @lines;
    run_policy(
        Azure::SDK::Core::Policy::Diagnostics->new(
            enabled => 1,
            logger  => sub ($line) { push @lines, $line },
        ),
        make_request(url => 'https://example.test/resource?sig=super-secret-signature'),
    );

    ok(scalar @lines, 'logger received output');
    unlike("@lines", qr/super-secret-signature/, 'secret query value never logged');
    like("@lines", qr/\Q?[redacted]\E/, 'query string redacted in logs');
};

subtest 'Storage::DateHeader refreshes x-ms-date on every retry and runs on SAS clients' => sub {
    require Azure::SDK::Core::ClientOptions;
    require Azure::SDK::Core::Credential::Sas;
    require Azure::SDK::Core::Pipeline;
    require Azure::SDK::Core::Policy::Retry;
    require Azure::SDK::Storage::Blobs;
    require Azure::SDK::Storage::DateHeader;
    require Azure::SDK::Storage::Queues;
    require Azure::SDK::Storage::Tables;

    my @epochs = (0, 60);
    my @dates;
    my $attempts = 0;

    my $pipeline = Azure::SDK::Core::Pipeline->new(
        policies => [
            Azure::SDK::Core::Policy::Retry->new(
                max_retries => 2,
                sleeper     => sub ($s) { },
            ),
            Azure::SDK::Storage::DateHeader->new(
                clock => sub { shift @epochs },
            ),
        ],
        transport => DateRecordingTransport->new(
            dates_ref    => \@dates,
            attempts_ref => \$attempts,
        ),
    );

    my $res = $pipeline->send(Azure::SDK::Core::Context->new, make_request());
    is($res->status, 200, 'retried request succeeds');
    is_deeply(
        \@dates,
        [
            'Thu, 01 Jan 1970 00:00:00 GMT',
            'Thu, 01 Jan 1970 00:01:00 GMT',
        ],
        'DateHeader sets fresh RFC 1123 UTC x-ms-date on each retry',
    );

    my $sas = Azure::SDK::Core::Credential::Sas->new(token => '?sv=2025-11-05&sig=abc');
    for my $case (
        [ 'Blobs',  'https://acct.blob.core.windows.net',  sub ($c) { $c->core->send(make_request(url => 'https://acct.blob.core.windows.net/c')) } ],
        [ 'Queues', 'https://acct.queue.core.windows.net', sub ($c) { $c->core->send(make_request(url => 'https://acct.queue.core.windows.net/q')) } ],
        [ 'Tables', 'https://acct.table.core.windows.net', sub ($c) { $c->core->send(make_request(url => 'https://acct.table.core.windows.net/Tables')) } ],
    ) {
        my ($name, $endpoint, $invoke) = $case->@*;
        my @seen_dates;
        my $seen_count = 0;
        my $pkg = "Azure::SDK::Storage::$name";
        my $client = $pkg->new(
            endpoint   => $endpoint,
            credential => $sas,
            options    => Azure::SDK::Core::ClientOptions->new(
                diagnostics_enabled => 0,
                max_retries         => 0,
                transport           => DateRecordingTransport->new(
                    dates_ref    => \@seen_dates,
                    attempts_ref => \$seen_count,
                    statuses     => [200],
                ),
            ),
        );
        $invoke->($client);
        like(
            $seen_dates[0] // '',
            qr/\A[A-Z][a-z]{2}, \d{2} [A-Z][a-z]{2} \d{4} \d{2}:\d{2}:\d{2} GMT\z/,
            "$name SAS request sets RFC 1123 UTC x-ms-date without Shared Key",
        );
    }
};

done_testing();
