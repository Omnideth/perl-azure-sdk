use v5.36;
use feature 'class';
no warnings 'experimental::class';

use FindBin qw($Bin);
use lib "$Bin/../../src/lib";
use File::Spec ();
use JSON::PP ();
use URI ();
use URI::Escape ();
use Test::More;
use Azure::SDK::Core::ClientOptions;
use Azure::SDK::Core::Response;
use Azure::SDK::Storage::Queues;
use Azure::SDK::Storage::Tables;

class VisualProbeTransport {
    field $service :param;
    field $retained :reader = undef;
    field @seen;

    method seen () { return [@seen]; }

    method send ($request) {
        push @seen, $request;
        my $step = scalar @seen;
        my $uri = URI->new($request->url);
        my $path = URI::Escape::uri_unescape($uri->path);
        my %query = $uri->query_form;
        Test::More::is($uri->host, "perlsdklivetest.$service.core.windows.net", 'expected account endpoint');

        if ($service eq 'queue') {
            if ($step == 1 && $request->method eq 'PUT') {
                $retained = { name => substr($path, 1) };
                Test::More::like($retained->{name}, qr/\Aperl-sdk-visual-queue-\d+-\d+\z/, 'unique visual queue');
                return Azure::SDK::Core::Response->new(status => 201);
            }
            if ($step == 2 && $request->method eq 'POST' && $path eq "/$retained->{name}/messages") {
                Test::More::is($query{messagettl}, -1, 'message does not expire');
                Test::More::is($query{visibilitytimeout}, 0, 'message immediately visible');
                Test::More::like($request->body, qr/Perl Azure SDK Queue visual verification/, 'expected message sent');
                $retained->{message} = 'Perl Azure SDK Queue visual verification';
                return Azure::SDK::Core::Response->new(
                    status => 201,
                    body => '<QueueMessagesList><QueueMessage><MessageId>fixture-id</MessageId>'
                        . '<PopReceipt>fixture-receipt</PopReceipt></QueueMessage></QueueMessagesList>',
                );
            }
            if ($step == 3 && $request->method eq 'GET' && $path eq "/$retained->{name}") {
                Test::More::is($query{comp}, 'metadata', 'read queue metadata/properties');
                return Azure::SDK::Core::Response->new(
                    status => 200,
                    headers => { 'x-ms-approximate-messages-count' => 1 },
                );
            }
            if ($step == 4 && $request->method eq 'GET' && $path eq "/$retained->{name}/messages") {
                Test::More::is($query{peekonly}, 'true', 'peek rather than consume');
                Test::More::is($query{numofmessages}, 1, 'one-message read');
                return Azure::SDK::Core::Response->new(
                    status => 200,
                    body => '<QueueMessagesList><QueueMessage><MessageId>fixture-id</MessageId>'
                        . "<MessageText>$retained->{message}</MessageText><DequeueCount>0</DequeueCount>"
                        . '</QueueMessage></QueueMessagesList>',
                );
            }
        }
        else {
            if ($step == 1 && $request->method eq 'POST' && $path eq '/Tables') {
                my $document = JSON::PP::decode_json($request->body);
                $retained = { name => $document->{TableName} };
                Test::More::like($retained->{name}, qr/\APerlSdkVisualTable\d+\z/, 'unique visual table');
                return Azure::SDK::Core::Response->new(status => 201, body => JSON::PP::encode_json($document));
            }
            if ($step == 2 && $request->method eq 'POST' && $path eq "/$retained->{name}") {
                my $document = JSON::PP::decode_json($request->body);
                Test::More::is($document->{PartitionKey}, 'visual', 'expected partition inserted');
                Test::More::is($document->{RowKey}, '001', 'expected row inserted');
                Test::More::is($document->{Message}, 'Perl Azure SDK Table visual verification', 'expected Message inserted');
                $retained->{entity} = { $document->%*, 'odata.etag' => 'fixture-etag' };
                return Azure::SDK::Core::Response->new(status => 204, headers => { etag => 'fixture-etag' });
            }
            if ($step == 3 && $request->method eq 'GET'
                && $path eq "/$retained->{name}(PartitionKey='visual',RowKey='001')") {
                return Azure::SDK::Core::Response->new(status => 200, body => JSON::PP::encode_json($retained->{entity}));
            }
            if ($step == 4 && $request->method eq 'GET' && $path eq "/$retained->{name}()") {
                Test::More::is($query{'$filter'}, "PartitionKey eq 'visual'", 'query exact partition');
                Test::More::is($query{'$top'}, 2, 'query detects extra entities');
                return Azure::SDK::Core::Response->new(
                    status => 200,
                    body => JSON::PP::encode_json({ value => [$retained->{entity}] }),
                );
            }
        }
        die "Unexpected $service visual request: step $step " . $request->method . " $path\n";
    }
}

my $constructor = \&Azure::SDK::Core::ClientOptions::new;
my $transport;
my $key = 'c3ludGhldGljLXByb2JlLWtleQ==';
my $connection = "DefaultEndpointsProtocol=https;AccountName=perlsdklivetest;AccountKey=$key;EndpointSuffix=core.windows.net";
local $ENV{ASPIRE_INTEGRATION_TESTS} = 1;
local $ENV{AZURE_SDK_TEST_MODE} = 'live';

{
    no warnings 'redefine';
    local *Azure::SDK::Core::ClientOptions::new = sub ($class, %args) {
        is($args{max_retries}, 0, 'visual retries disabled');
        return $constructor->($class, %args, transport => $transport);
    };
    for my $service (qw(queue table)) {
        my $alias = uc($service) . 'S_CONNECTIONSTRING';
        my $fallback = "ConnectionStrings__${service}s";
        my $endpoint_name = ucfirst($service) . 'Endpoint';
        my $script = File::Spec->rel2abs(
            File::Spec->catfile($Bin, '..', 'integration', 'storage', "$service-portal-visual-check.t"),
        );
        local $ENV{$alias} = '';
        local $ENV{$fallback} = $connection;
        for my $endpoint ('', ";$endpoint_name=https://perlsdklivetest.$service.core.windows.net/") {
            $transport = VisualProbeTransport->new(service => $service);
            local $ENV{$fallback} = $connection . $endpoint;
            subtest "$service actual visual script retains evidence$endpoint" => sub {
                my $result = do $script;
                die $@ if $@;
                die "Unable to load visual script: $!\n" unless defined $result;
            };
            is(scalar $transport->seen->@*, 4, "$service expected operations only; no cleanup");
            ok(defined $transport->retained, "$service evidence remains");
        }
        subtest "$service rejects emulator mode" => sub {
            local $ENV{AZURE_SDK_TEST_MODE} = 'emulator';
            do $script;
            like($@, qr/requires live mode/, 'mode guard fails explicitly');
            is(scalar $transport->seen->@*, 4, 'no extra requests');
        };
        subtest "$service rejects missing credentials" => sub {
            local $ENV{$fallback} = '';
            do $script;
            like($@, qr/did not inject/, 'missing credential fails explicitly');
            is(scalar $transport->seen->@*, 4, 'no extra requests');
        };
        for my $case (
            [ "DefaultEndpointsProtocol=https;AccountName=production;AccountKey=$key", qr/requires perlsdklivetest Shared Key/ ],
            [ "$connection;$endpoint_name=http://perlsdklivetest.$service.core.windows.net", qr/endpoint must use HTTPS outside loopback/ ],
            [ "$connection;$endpoint_name=https://production.$service.core.windows.net", qr/requires perlsdklivetest Shared Key/ ],
            [ 'DefaultEndpointsProtocol=https;AccountName=perlsdklivetest;SharedAccessSignature=sv=2025-11-05&sig=synthetic', qr/requires perlsdklivetest Shared Key/ ],
        ) {
            my ($unsafe, $expected_error) = $case->@*;
            subtest "$service rejects unsafe target" => sub {
                local $ENV{$alias} = $unsafe;
                do $script;
                like($@, $expected_error, 'guard rejects before requests');
                unlike("$@", qr/\Q$key\E/, 'credential not disclosed');
                is(scalar $transport->seen->@*, 4, 'no extra requests');
            };
        }
    }
}
done_testing();
