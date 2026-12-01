#!/usr/bin/env perl

use v5.36;
use feature 'class';
no warnings 'experimental::class';

use FindBin qw($Bin);
use lib "$Bin/../../src/lib";

use File::Path qw(make_path);
use File::Spec ();

use Azure::SDK::Core::ClientOptions;
use Azure::SDK::Core::Transport;
use Azure::SDK::Core::Transport::Default;
use Azure::SDK::Storage::Queues;

class QueueCaptureTransport :isa(Azure::SDK::Core::Transport) {
    use Carp qw(croak);

    field $output_dir :param;
    field $inner      :param = undef;
    field $next_fixture = undef;

    ADJUST {
        croak 'Queue capture output directory is required'
            unless defined $output_dir && length $output_dir;
        $inner //= Azure::SDK::Core::Transport::Default->new;
    }

    method capture_next ($name) {
        croak 'Queue fixture name must be a simple XML filename'
            unless defined $name && $name =~ /\A[A-Za-z0-9][A-Za-z0-9.-]*\.xml\z/;
        croak 'A Queue fixture capture is already pending'
            if defined $next_fixture;
        $next_fixture = $name;
        return $self;
    }

    method send ($request) {
        my $response = $inner->send($request);
        return $response unless defined $next_fixture;

        my $name = $next_fixture;
        $next_fixture = undef;
        my $body = $response->body // '';
        croak "Queue fixture '$name' response body is empty"
            unless length $body;

        my $path = File::Spec->catfile($output_dir, $name);
        open my $handle, '>:raw', $path
            or croak "Unable to write Queue fixture '$path': $!";
        print {$handle} $body;
        close $handle
            or croak "Unable to close Queue fixture '$path': $!";
        say "captured=$name status=" . $response->status;
        return $response;
    }
}

my $connection_string = $ENV{QUEUES_CONNECTIONSTRING}
    // $ENV{'ConnectionStrings__queues'};
die "Aspire did not inject a Queue connection string\n"
    unless defined $connection_string && length $connection_string;

my $fixture_dir = File::Spec->rel2abs(
    $ENV{AZURE_SDK_QUEUE_FIXTURE_DIR} // '../../tests/fixtures/queue',
    $Bin,
);
make_path($fixture_dir);

my $transport = QueueCaptureTransport->new(output_dir => $fixture_dir);
my $client = Azure::SDK::Storage::Queues->new(
    connection_string => $connection_string,
    options => Azure::SDK::Core::ClientOptions->new(
        diagnostics_enabled => 0,
        max_retries         => 0,
        transport           => $transport,
    ),
);

my @queues = qw(phase4-fixture-alpha phase4-fixture-beta);
END {
    eval { $client->delete_queue($_, if_exists => 1) } for @queues;
}

$client->delete_queue($_, if_exists => 1) for @queues;
$client->create_queue(
    $queues[0],
    metadata => { Purpose => 'protocol-fixture', sequence => 1 },
);
$client->create_queue(
    $queues[1],
    metadata => { Purpose => 'protocol-fixture', sequence => 2 },
);

$transport->capture_next('error-queue-already-exists.xml');
eval { $client->create_queue($queues[0]) };
die "Expected QueueAlreadyExists while capturing duplicate creation\n"
    unless ref $@ && $@->isa('Azure::SDK::Core::Error')
    && ($@->code // '') eq 'QueueAlreadyExists';

$transport->capture_next('list-queues-page-1.xml');
my $first_page = $client->list_queues(
    prefix           => 'phase4-fixture-',
    max_results      => 1,
    include_metadata => 1,
);
die "First Queue fixture page did not return a continuation marker\n"
    unless $first_page->has_more;

$transport->capture_next('list-queues-page-2.xml');
$client->list_queues(
    prefix           => 'phase4-fixture-',
    marker           => $first_page->next_marker,
    max_results      => 1,
    include_metadata => 1,
);

$transport->capture_next('error-queue-not-found.xml');
eval { $client->receive_messages('phase4-fixture-missing') };
die "Expected QueueNotFound while capturing a missing queue\n"
    unless ref $@ && $@->isa('Azure::SDK::Core::Error')
    && ($@->code // '') eq 'QueueNotFound';

$transport->capture_next('send-message.xml');
my $sent = $client->send_message($queues[0], 'captured <message> & queue');

$transport->capture_next('peek-messages.xml');
$client->peek_messages($queues[0], max_messages => 1);

$transport->capture_next('receive-messages.xml');
my $received = $client->receive_messages(
    $queues[0],
    max_messages       => 1,
    visibility_timeout => 30,
);
die "Queue fixture receive returned no message\n" unless @{$received};
$client->delete_message(
    $queues[0],
    $received->[0]->message_id,
    $received->[0]->pop_receipt,
);

$client->delete_queue($_) for @queues;
@queues = ();
say 'Queue protocol fixture capture complete';